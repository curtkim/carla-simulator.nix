# Sources of the dependencies that the CARLA >= 1.0 (UE5) CMake build
# fetches with FetchContent. They are fetched by Nix and handed to
# CMake via FETCHCONTENT_SOURCE_DIR_<NAME>, with the network disabled.
# Versions follow CMake/Options.cmake of CARLA 1.0; the "carla"
# branches of rpclib and recastnavigation are pinned to a commit.
{ lib, fetchzip, fetchurl }:

let
  sources = {
    sqlite3 = fetchzip {
      url = "https://www.sqlite.org/2025/sqlite-amalgamation-3500400.zip";
      hash = "sha256-vLUvLKTCy+x0q1lNt+xozxZtB/QX4wVPQfb7czjVvJo=";
    };
    zlib = fetchzip {
      url = "https://github.com/madler/zlib/archive/refs/tags/v1.3.1.zip";
      hash = "sha256-TkPLWSN5QcPlL9D0kc/yhH0/puE9bFND24aj5NVDKYs=";
    };
    libpng = fetchzip {
      url = "https://github.com/pnggroup/libpng/archive/refs/tags/v1.6.40.zip";
      hash = "sha256-Rad7Y5Z9PUCipBTQcB7LEP8fIVTG3JsnMeknUkZ/rRg=";
    };
    # The CMake flavour of the Boost release: unlike the b2 tarball
    # (boost190.src), it keeps the per-library include directories
    # that Boost's CMake build needs.
    boost = fetchzip {
      url = "https://github.com/boostorg/boost/releases/download/boost-1.90.0/boost-1.90.0-cmake.tar.xz";
      hash = "sha256-edliafBdk7yzlsCSO0/qn+mYvSjWBdhR0UKjakI6kR0=";
    };
    eigen = fetchzip {
      url = "https://gitlab.com/libeigen/eigen/-/archive/3.4.0/eigen-3.4.0.tar.gz";
      hash = "sha256-1/4xMetKMDOgZgzz3WMxfHUEpmdAm52RqZvz6i0mLEw=";
    };
    rpclib = fetchzip {
      url = "https://github.com/carla-simulator/rpclib/archive/bbfe141f4b5c1396cedb91071f8a839a6fa9de35.tar.gz";
      hash = "sha256-Zw4GR2B60fqMzlw2HDbO7reD5kLCHRslLoU1nomcKLo=";
    };
    recastnavigation = fetchzip {
      url = "https://github.com/carla-simulator/recastnavigation/archive/e23d9199687d8032b8163c4cb1cb9c8f0bc38fbe.tar.gz";
      hash = "sha256-Z2XXm0pn+UWqIZcT0f/djIZOv00Rzh21D+so8O5pPX0=";
    };
  };
in
{
  inherit sources;

  # Some dependencies modify their source tree while configuring
  # (e.g. zlib renames zconf.h), so give CMake writable copies.
  preConfigure = ''
    mkdir -p "$NIX_BUILD_TOP/carla-deps"
  '' + lib.concatStrings (lib.mapAttrsToList (name: src: ''
    cp -r --no-preserve=mode ${src} "$NIX_BUILD_TOP/carla-deps/${name}"
    appendToVar cmakeFlags "-DFETCHCONTENT_SOURCE_DIR_${lib.toUpper name}=$NIX_BUILD_TOP/carla-deps/${name}"
  '') sources);

  cmakeFlags = [
    "-DFETCHCONTENT_FULLY_DISCONNECTED=ON"
    "-DCMAKE_BUILD_TYPE=Release"
    "-DBUILD_CARLA_UNREAL=OFF"
    "-DBUILD_CARLA_SERVER=OFF"
    "-DBUILD_LIBCARLA_TESTS=OFF"
    "-DBUILD_EXAMPLES=OFF"
    "-DBUILD_OSM_WORLD_RENDERER=OFF"
    "-DENABLE_ROS2=OFF"
    "-DCARLA_DLSS_SDK_PATH=disabled"
  ];
}
