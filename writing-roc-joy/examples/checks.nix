# Builds the Joy example offline against the pinned Joy and joy-html release
# tarballs with the Roc 0.1.0 release binary, then runs it in headless
# Chromium with Joy's JavaScript runtime and checks what it rendered and drew.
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
  joy = pkgs.fetchurl {
    url = "https://github.com/niclas-ahden/joy/releases/download/0.35.0/FtRCTy7CSPSdS2vLzGJPwYfcGurQfoaADXPNT8aJBBCr.tar.zst";
    hash = "sha256-M4IqsmDSxNVnRG+aXfL/MNyRWjYdySzAW4g/L/QkysI=";
  };
  html = pkgs.fetchurl {
    url = "https://github.com/niclas-ahden/joy-html/releases/download/0.18.0/6XAQypURmG12GNMHHZmjcXVGtctYy52mmPZoaUMWejRK.tar.zst";
    hash = "sha256-6FlEAvDWaBqEcgS/vPG/HzM3AcpnvG2vYKwJgYEwbt4=";
  };
  # Chromium runs on Linux only here; the Darwin check stops after the build.
  browserCheck = pkgs.stdenv.hostPlatform.isLinux;
in
pkgs.runCommand "writing-roc-joy-examples" {
  nativeBuildInputs = [ roc pkgs.zstd pkgs.gnutar pkgs.gnused pkgs.nodejs ]
    ++ pkgs.lib.optional browserCheck pkgs.chromium;
} ''
  export HOME="$TMPDIR/home" XDG_CACHE_HOME="$TMPDIR/cache"
  mkdir -p "$HOME" work/joy work/html
  cd work
  tar --zstd -xf ${joy} -C joy
  tar --zstd -xf ${html} -C html
  sed -i 's|html: "https://[^"]*joy-html[^"]*"|html: "../html/main.roc"|' joy/main.roc
  cp ${./game-shell/app.roc} app.roc
  chmod u+w app.roc
  roc fmt --check app.roc
  sed -i -e 's|pf: platform "https://[^"]*"|pf: platform "joy/main.roc"|' \
         -e 's|html: "https://[^"]*"|html: "html/main.roc"|' app.roc
  roc check app.roc
  roc test app.roc
  mkdir site
  roc build --target=wasm32 --output=site/app.wasm app.roc
  ${pkgs.lib.optionalString browserCheck ''
    cp joy/www/runtime.js site/
    cp -r joy/www/features site/
    cp ${./game-shell/index.html} site/index.html
    node ${./game-shell/check.mjs} site ${pkgs.lib.getExe pkgs.chromium} "$TMPDIR/chromium"
  ''}
  touch "$out"
''
