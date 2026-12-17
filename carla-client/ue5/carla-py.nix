# Python API of CARLA >= 1.0 (UE5), built from source. The top-level
# CMake project builds LibCarla and its dependencies, then its
# carla-python-api target builds the wheel with scikit-build-core.
{ lib
, callPackage
, buildPythonPackage
, python
, carla-src
, cmake
, ninja
, pypaInstallHook
, build
, scikit-build-core
, wheel
, numpy
, shapely
, networkx
, typing-extensions
}:

let
  deps = callPackage ./deps.nix { };
in
buildPythonPackage {
  pname = "carla-py";
  version = carla-src.meta.version;

  src = carla-src;
  pyproject = false;

  nativeBuildInputs = [
    cmake
    ninja
    pypaInstallHook
    build
    scikit-build-core
    wheel
  ];

  # numpy is also queried at configure time
  dependencies = [
    numpy
    shapely
    networkx
    typing-extensions
  ];

  # The wheel build runs without network access: do not let
  # `python -m build` create an isolated environment.
  postPatch = ''
    substituteInPlace PythonAPI/CMakeLists.txt \
      --replace-fail "    --wheel" "    --wheel --no-isolation"
  '';

  inherit (deps) preConfigure;

  cmakeFlags = deps.cmakeFlags ++ [
    "-DCARLA_RELEASE_VERSION=${carla-src.meta.version}"
    "-DBUILD_CARLA_CLIENT=ON"
    "-DBUILD_PYTHON_API=ON"
    "-DPython3_EXECUTABLE=${python.interpreter}"
  ];

  buildPhase = ''
    runHook preBuild
    cmake --build . --target carla-python-api
    # pypaInstallHook installs the wheels in ./dist
    ln -s PythonAPI/dist dist
    runHook postBuild
  '';
  # Install the wheel with pypaInstallHook, not with `ninja install`
  dontUseNinjaInstall = true;

  postInstall = ''
    cp -r $src/PythonAPI/carla/agents $out/${python.sitePackages}
  '';

  pythonImportsCheck = [ "carla" ];

  passthru = {
    src = carla-src; # for ../carla-py/scripts.nix
  };

  meta = {
    description = "Python API of the CARLA simulator";
    homepage = "https://carla.org/";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
