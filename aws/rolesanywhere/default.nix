# CDK app for IAM Roles Anywhere. The host list and root cert come from the flake
# (see `rolesanywhere` in flake.nix); node_modules is pinned by package-lock.json.
{
  lib,
  buildNpmPackage,
  importNpmLock,
  nodejs,
  makeWrapper,
}:

buildNpmPackage {
  pname = "rolesanywhere-cdk";
  version = "0";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./package.json
      ./package-lock.json
      ./tsconfig.json
      ./bin
      ./lib
    ];
  };

  npmDeps = importNpmLock { npmRoot = ./.; };
  npmConfigHook = importNpmLock.npmConfigHook;

  nativeBuildInputs = [ makeWrapper ];

  # Typecheck and compile to dist/.
  buildPhase = ''
    runHook preBuild
    npx tsc -p .
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/libexec $out/bin
    cp -r dist node_modules package.json $out/libexec/
    makeWrapper ${nodejs}/bin/node $out/bin/rolesanywhere-app \
      --add-flags $out/libexec/dist/bin/app.js
    makeWrapper ${nodejs}/bin/node $out/bin/cdk \
      --add-flags $out/libexec/node_modules/aws-cdk/bin/cdk
    runHook postInstall
  '';
}
