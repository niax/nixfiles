# A CDK app in aws/<name>/ (bin/app.ts, lib/); node_modules is pinned by its package-lock.json.
# Provides `<name>-app` (the synth entry point) and `cdk`.
{
  name,
  root,
  lib,
  buildNpmPackage,
  importNpmLock,
  nodejs,
  makeWrapper,
}:

buildNpmPackage {
  pname = "${name}-cdk";
  version = "0";

  src = lib.fileset.toSource {
    inherit root;
    fileset = lib.fileset.unions [
      (root + "/package.json")
      (root + "/package-lock.json")
      (root + "/tsconfig.json")
      (root + "/bin")
      (root + "/lib")
    ];
  };

  npmDeps = importNpmLock { npmRoot = root; };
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
    makeWrapper ${nodejs}/bin/node $out/bin/${name}-app \
      --add-flags $out/libexec/dist/bin/app.js
    makeWrapper ${nodejs}/bin/node $out/bin/cdk \
      --add-flags $out/libexec/node_modules/aws-cdk/bin/cdk
    runHook postInstall
  '';
}
