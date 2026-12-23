{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  version = "1.8.1";

  # Prebuilt release binaries. The upstream build needs the Rust workspace,
  # a pnpm-built UI bundle and a musl/glibc toolchain, so we repackage the
  # official static binaries instead of rebuilding from source.
  sources = {
    x86_64-linux = {
      url = "https://github.com/agentgateway/agentgateway/releases/download/v${version}/agentgateway-linux-amd64";
      hash = "sha256-ae0RnXlLdy6uq4TnOEBDqFV8OzNsehmIKErWglSbsZE=";
    };
    aarch64-linux = {
      url = "https://github.com/agentgateway/agentgateway/releases/download/v${version}/agentgateway-linux-arm64";
      hash = "sha256-yAZVhZZHRARoZ5+TZEUDhgrCMgFuvaVzZNtXz8IsSl4=";
    };
    aarch64-darwin = {
      url = "https://github.com/agentgateway/agentgateway/releases/download/v${version}/agentgateway-darwin-arm64";
      hash = "sha256-kDUZWeHZ6/j3juyRXqFRAO8dkOrCy65bt2TlWrpc6UU=";
    };
  };

  source =
    sources.${stdenvNoCC.hostPlatform.system}
      or (throw "agentgateway: unsupported system ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  pname = "agentgateway";
  inherit version;

  src = fetchurl { inherit (source) url hash; };

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  # The released binary is already final; keep its bytes (and the ad-hoc
  # code signature on darwin) exactly as published.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/agentgateway
    runHook postInstall
  '';

  meta = {
    description = "Agentic proxy for AI agents and MCP servers";
    homepage = "https://agentgateway.dev";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "agentgateway";
    platforms = builtins.attrNames sources;
  };
}
