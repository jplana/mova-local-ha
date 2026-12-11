# mova-local as a plain stdlib Python app: the source tree plus a wrapper that runs
# `python3 -m mova_local <options.json> <data dir>` with ffmpeg and openssl on PATH.
# Python 3.13+ for ssl's TLS-PSK server callback (the built-in hub's broker; see Dockerfile).
{ lib, stdenvNoCC, makeWrapper, python313, ffmpeg, openssl }:

let
  version = (lib.importTOML ../pyproject.toml).project.version;
in
stdenvNoCC.mkDerivation {
  pname = "mova-local";
  inherit version;

  src = lib.fileset.toSource {
    root = ../.;
    fileset = ../mova_local;
  };

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib/mova-local $out/bin
    cp -r mova_local $out/lib/mova-local/
    makeWrapper ${python313.interpreter} $out/bin/mova-local \
      --add-flags "-m mova_local" \
      --set PYTHONPATH $out/lib/mova-local \
      --set PYTHONDONTWRITEBYTECODE 1 \
      --set PYTHONUNBUFFERED 1 \
      --prefix PATH : ${lib.makeBinPath [ ffmpeg openssl ]}
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    PYTHONPATH=$out/lib/mova-local ${python313.interpreter} -c '
    import ssl, sys
    import mova_local.__main__
    assert sys.version_info >= (3, 13), sys.version
    assert hasattr(ssl.SSLContext, "set_psk_server_callback"), "no TLS-PSK"
    '
    runHook postInstallCheck
  '';

  meta = {
    description = "Local stand-in for the MOVA robot vacuum cloud (jplana's fork, for NixOS)";
    license = lib.licenses.mit;
    mainProgram = "mova-local";
    platforms = lib.platforms.unix;
  };
}
