# LibCarla client of CARLA >= 1.0 (UE5), built from source with the
# top-level CMake project. Installs the static library, its headers and
# a CMake package (find_package (Carla) -> Carla::carla-client).
{ lib
, stdenv
, callPackage
, cmake
, ninja
, python3
, carla-src
}:

let
  deps = callPackage ./deps.nix { };
in
stdenv.mkDerivation {
  pname = "libcarla-client";
  version = carla-src.meta.version;

  src = carla-src;

  nativeBuildInputs = [ cmake ninja python3 ];

  # CARLA always requests Boost.Python, which Boost refuses to configure
  # when BOOST_ENABLE_PYTHON follows BUILD_PYTHON_API=OFF.
  postPatch = ''
    substituteInPlace CMake/Dependencies.cmake \
      --replace-fail \
        'carla_dependency_option (BOOST_INCLUDE_LIBRARIES "''${BOOST_INCLUDED_PROJECTS}")' \
        'if (NOT BUILD_PYTHON_API)
           list (REMOVE_ITEM BOOST_INCLUDED_PROJECTS python)
         endif ()
         carla_dependency_option (BOOST_INCLUDE_LIBRARIES "''${BOOST_INCLUDED_PROJECTS}")'
  '';

  inherit (deps) preConfigure;

  cmakeFlags = deps.cmakeFlags ++ [
    "-DCARLA_RELEASE_VERSION=${carla-src.meta.version}"
    "-DBUILD_CARLA_CLIENT=ON"
    "-DBUILD_PYTHON_API=OFF"
  ];

  ninjaFlags = [ "carla-client" ];

  meta = {
    description = "CARLA client library (LibCarla)";
    homepage = "https://carla.org/";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
