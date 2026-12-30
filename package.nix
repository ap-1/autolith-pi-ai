{
  lib,
  stdenv,
  bun,
  bun2nix,
  makeWrapper,
}:

stdenv.mkDerivation {
  pname = "autolith-pi-ai";
  inherit (lib.importJSON ./helper/package.json) version;
  src = ./helper;

  nativeBuildInputs = [
    bun2nix.hook
    makeWrapper
  ];

  bunDeps = bun2nix.fetchBunDeps { bunNix = ./helper/bun.nix; };
  bunInstallFlags = [
    "--linker=hoisted"
    "--backend=copyfile"
    "--production"
  ];

  buildPhase = ''
    bun build --target=bun src/main.ts --outdir dist
  '';

  installPhase = ''
    mkdir -p $out/lib/native
    cp -r dist $out/lib/dist
    find node_modules/@oh-my-pi -name '*.node' ! -name '*-modern.node' -exec cp {} $out/lib/native/ \;
    makeWrapper ${lib.getExe bun} $out/bin/autolith-pi-ai \
      --unset ANTHROPIC_API_KEY \
      --unset ANTHROPIC_OAUTH_TOKEN \
      --add-flags "--no-install $out/lib/dist/main.js"
  '';

  meta.mainProgram = "autolith-pi-ai";
}
