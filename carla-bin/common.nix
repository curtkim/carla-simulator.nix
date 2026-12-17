{ version
, src-hash
}:
{ lib
, alsa-lib
, autoPatchelfHook
, dbus
, libpulseaudio
, libxfixes
, libxtst
, wayland
, fetchurl
, jq
, libglvnd
, libusb1
, libxkbcommon
, llvmPackages
, makeWrapper
, patchelf
, pigz
, stdenv
, systemd
, vulkan-loader
, libx11
, libxscrnsaver
, libxcursor
, libxext
, libxi
, libxinerama
, libxrandr
, libxxf86vm
, zlib
, symlinkJoin
, unzip
}:

let
  # CARLA 1.0 and later is built with Unreal Engine 5: the project is
  # named CarlaUnreal instead of CarlaUE4, the release is hosted
  # elsewhere and the tarball has a top-level directory.
  isUE5 = lib.versionAtLeast version "1.0";
  project = if isUE5 then "CarlaUnreal" else "CarlaUE4";
  launcher = "${project}.sh";
  binary = "${project}/Binaries/Linux/${project}-Linux-Shipping";
  extraLibs = [
    libglvnd
    libxkbcommon
    systemd                     # for libudev
    libx11
    libxscrnsaver
    libxcursor
    libxext
    libxi
    libxinerama
    libxrandr
    libxxf86vm
    vulkan-loader
  ];
  # Use our own wrapper in $out/bin/ instead of the original CarlaUE4.sh in $out/
  wrapCarla = ''
    rm -f $out/${launcher}
    makeWrapper $out/${binary} $out/bin/${launcher} \
      --prefix LD_LIBRARY_PATH : '${lib.makeLibraryPath extraLibs}' \
      --add-flags ${project}
  '';
  carla = stdenv.mkDerivation rec {
    pname = "carla-bin";
    inherit version;
    src = fetchurl {
      url = if isUE5
            then "https://downloads.carlasim.com/Linux/CARLA_${version}.tar.gz"
            else "https://carla-releases.s3.us-east-005.backblazeb2.com/Linux/CARLA_${version}.tar.gz";
      sha256 = src-hash;
    };

    nativeBuildInputs = [
      pigz
      patchelf
    ];
    buildInputs = [
      autoPatchelfHook
      makeWrapper
      llvmPackages.openmp
      libusb1
      zlib
    ] ++ lib.optionals isUE5 (extraLibs ++ [
      # The UE5 binary links these directly (UE4 loaded them with dlopen)
      alsa-lib
      dbus
      libpulseaudio
      libxfixes
      libxtst
      wayland
    ]);

    # The DLSS libraries of the UE5 release load the NVIDIA driver
    # (libcuda, libnvidia-*) from the host at runtime.
    # (Attribute absent for UE4 releases to keep their derivations unchanged.)
    ${if isUE5 then "autoPatchelfIgnoreMissingDeps" else null} = [
      "libcuda.so.1"
      "libnvidia-*"
      # Old name of libGLESv1_CM, not provided by libglvnd
      "libGLES_CM.so.1"
      # Steam integration of the engine, unused by CARLA
      "libsteam_api.so"
    ];

    dontUnpack = true;
      installPhase = ''
      mkdir -p $out
      cd $out
      pigz -dc $src | tar xf -${lib.optionalString isUE5 " --strip-components=1"}
    '';

    postFixup = lib.optionalString (!isUE5) ''
      for i in libChronoModels_robot.so libChronoEngine_vehicle.so libChronoEngine.so libChronoModels_vehicle.so; do
        patchelf --replace-needed libomp.so.5 libomp.so $out/CarlaUE4/Plugins/Carla/CarlaDependencies/lib/$i
      done
    '' + wrapCarla + "\n";

    meta.mainProgram = launcher;

    /**
      Create CARLA installation extended with given assets.

      # Arguments

      - [assets] List of tarballs, zip files or derivations with
        assets. Using derivations has the advantage that the same
        asset can be reused in multiple versions of CARLA without
        consuming additional storage space.

      # Examples

      let
        maps = pkgs.fetchurl {
          url = "https://carla-releases.s3.us-east-005.backblazeb2.com/Windows/AdditionalMaps_0.9.15.zip";
          hash = "sha256-3w6K/5+xGBXJgPtu4Yt6SdGTCts6PGErsuaishpO6Xg=";
        };
        maps-derivation = pkgs.runCommand "carla-maps" {
          nativeBuildInputs = [ pkgs.unzip ];
        } ''mkdir $out && cd $out && unzip ${maps}'';
      in {
        carla-with-maps = carla-bin-0_9_15.withAssets [ maps ];
        carla-with-maps2 = carla-bin-0_9_15.withAssets [ maps-derivation ];
      }

      For CARLA >= 1.0 (UE5), assets are content packs, such as
      AdditionalMaps_1.0.tar.gz: tarballs with a single <Pack>/
      directory, or derivations containing an extracted <Pack>/
      directory. They are installed to CarlaUnreal/Packs/<Pack> as
      Tools/carla_pack.py install does, and loaded at server start.

      let
        maps = pkgs.fetchurl {
          url = "https://downloads.carlasim.com/Linux/AdditionalMaps_1.0.tar.gz";
          hash = "sha256-Xs9W2kZSxmSqn8KgvdIe4Ly5MahNT3F1VZrzYjSuVaQ=";
        };
      in carla-bin-1_0.withAssets [ maps ]
    */
    passthru.withAssets = assets:
      if isUE5 then withContentPacks assets else
      symlinkJoin {
      name = "carla-with-assets";
      paths = [
        carla
      ] ++ builtins.filter (f: (builtins.readFileType f) == "directory") assets;

      nativeBuildInputs = [ makeWrapper unzip ];
      postBuild = ''
        pushd $out
        for asset in ${builtins.concatStringsSep " " assets}; do
          [[ -d $asset ]] && continue
          case $asset in
            *.tar*) tar xf $asset;;
            *.zip)  unzip -o $asset;;
            *) echo >&2 "Unknown asset type: $asset"; exit 1;;
          esac
        done
        popd

        rm $out/bin/${launcher} $out/${binary}
        # Carla/UE4 determines root directory for finding assets based
        # on the real path of its executable. Therefore, we have to copy
        # the main executable to let CARLA search
        # /nix/store/...carla-with-assets instead of
        # /nix/store/...carla-bin... path.
        cp {${carla},$out}/${binary}
        ${wrapCarla}
      '';
      meta.mainProgram = launcher;
    };
  };

  # UE5 counterpart of withAssets: install content packs the way
  # Tools/carla_pack.py install does, without its sha256 verification
  # (fetchurl's hash covers the tarball).
  withContentPacks = packs: symlinkJoin {
    name = "carla-with-assets";
    paths = [ carla ];

    nativeBuildInputs = [ makeWrapper jq ];
    postBuild = ''
      packsDir=$out/${project}/Packs
      mkdir -p $packsDir
      baseRelease=$(cat ${carla}/${project}/BaseRelease)
      for pack in ${builtins.concatStringsSep " " packs}; do
        if [[ -d $pack ]]; then
          ln -s $pack/* $packsDir/
        else
          case $pack in
            *.tar*) tar xf $pack -C $packsDir;;
            *) echo >&2 "Unknown content pack type: $pack"; exit 1;;
          esac
        fi
      done
      for manifest in $packsDir/*/carla-pack.json; do
        packBase=$(jq -r .base_release $manifest)
        packPlatform=$(jq -r .platform $manifest)
        if [[ $packBase != "$baseRelease" || $packPlatform != Linux ]]; then
          echo >&2 "$(jq -r .name $manifest): built for $packBase ($packPlatform), server is $baseRelease"
          exit 1
        fi
      done

      rm $out/bin/${launcher} $out/${binary}
      # As for UE4: the engine finds the project from the real path of
      # its executable, so it must live in this output.
      cp {${carla},$out}/${binary}
      ${wrapCarla}
    '';
    meta.mainProgram = launcher;
  };
in
carla
