# Pi Roam, from the official Linux build: a folder with the app, Node and the
# pi-env daemons side by side, as its installer lays it out. It needs exactly
# these versions of Node and esbuild, so they aren't taken from nixpkgs.
#
# manifest.json is upstream's, and names every file with its hash.
# To update: `just roam-update`, deploy, then restart pi-roam on pipit.
# @see: https://github.com/earendil-works/pi/blob/main/apps/roam/docs/install.md
{ lib, stdenv, fetchurl, autoPatchelfHook }:
let
  manifest = lib.importJSON ./manifest.json;
  fetch = piece: fetchurl {
    url = "https://dl.earendil.com/pi-roam/stable/files/${piece.file}";
    inherit (piece) sha256;
  };
in
assert manifest.format == 2;
stdenv.mkDerivation {
  pname = "pi-roam";
  version = manifest.build;

  dontUnpack = true;
  # Prebuilt, and the daemons for other systems aren't ours to touch
  dontStrip = true;
  dontPatchShebangs = true;
  # The links to esbuild for other platforms lead nowhere, as upstream's do
  dontCheckForBrokenSymlinks = true;

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];
  dontAutoPatchelf = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/node $out/pi-env
    tar -xzf ${fetch manifest.pieces.pi-roam} -C $out
    tar -xzf ${fetch manifest.pieces.node.linux-arm64} -C $out/node
    # Every system's daemon: Roam copies them to the SSH hosts it works on
    ${lib.concatMapStringsSep "\n"
      (piece: "tar -xzf ${fetch piece} -C $out/pi-env")
      (lib.attrValues manifest.pieces.piEnv)}
    runHook postInstall
  '';

  # Only Node is linked dynamically
  postFixup = ''
    autoPatchelf $out/node
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    [ "$($out/node/bin/node --version)" = ${manifest.node} ]
    $out/node/bin/esbuild --version
    $out/bin/pi-roam --help > /dev/null
  '';

  meta = {
    description = "Agent platform by Earendil: a server that people and agents use from a browser";
    homepage = "https://pi.dev";
    platforms = [ "aarch64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "pi-roam";
  };
}
