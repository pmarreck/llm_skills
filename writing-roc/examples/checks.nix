# Builds and runs the writing-roc examples offline with the Roc 0.1.0 release
# binary: check, test and format the quick-reference example, then build the
# wasm platform example with a Zig host and run it in Node.js against a stand-in
# math library.
{ pkgs }:
let
  release = {
    x86_64-linux = { asset = "linux_x86_64"; hash = "sha256-QPPkP3YtvxhZcgFzmm9kW63NBe2/nqNTgFxUU6kzbP0="; };
    aarch64-linux = { asset = "linux_arm64"; hash = "sha256-Y1w4oBKP3HfP5PIl7NLiE+JPBP5l48y6/qXKIOBB0B8="; };
    aarch64-darwin = { asset = "macos_apple_silicon"; hash = "sha256-YUPtfrK1vrrvpsS0j5fe3g6XZE1P3gdrYlgHbL7PxQQ="; };
  }.${pkgs.stdenv.hostPlatform.system};
  roc = pkgs.stdenvNoCC.mkDerivation {
    pname = "roc";
    version = "0.1.0";
    src = pkgs.fetchurl {
      url = "https://github.com/roc-lang/roc/releases/download/0.1.0/roc-${release.asset}-0.1.0.tar.gz";
      inherit (release) hash;
    };
    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      install -Dm755 "$(find . -name roc -type f | head -n 1)" "$out/bin/roc"
      runHook postInstall
    '';
  };
in
pkgs.runCommand "writing-roc-examples" {
  nativeBuildInputs = [ roc pkgs.zig_0_17 pkgs.wabt pkgs.nodejs ];
} ''
  export HOME="$TMPDIR/home" XDG_CACHE_HOME="$TMPDIR/cache"
  export ZIG_GLOBAL_CACHE_DIR="$TMPDIR/zig-global" ZIG_LOCAL_CACHE_DIR="$TMPDIR/zig-local"
  mkdir -p "$HOME"
  cp -r ${./.} examples
  chmod -R u+w examples
  cd examples

  roc version
  roc fmt --check main.roc Label.roc
  roc check main.roc
  roc test main.roc

  cd wasm-platform
  roc fmt --check .
  roc test app.roc
  mkdir -p platform/targets/wasm32
  zig build-obj -target wasm32-freestanding -O ReleaseSmall -fno-entry \
    platform/host.zig -femit-bin=platform/targets/wasm32/host.wasm
  roc build --target=wasm32 --output=example.wasm app.roc
  wat2wasm library.wat -o library.wasm
  node run.mjs example.wasm library.wasm
  touch "$out"
''
