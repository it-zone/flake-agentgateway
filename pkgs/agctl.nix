{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  version = "1.8.1";

  sources = {
    x86_64-linux = {
      url = "https://github.com/agentgateway/agentgateway/releases/download/v${version}/agctl-linux-amd64";
      hash = "sha256-dHItNf7rfJbIAO8jJCW8KTHsZwekoprO2XGIwOmdsbc=";
    };
    aarch64-linux = {
      url = "https://github.com/agentgateway/agentgateway/releases/download/v${version}/agctl-linux-arm64";
      hash = "sha256-G4xkxeqr2GWJ1rw6PX2ZgrbRwb517nSwLWtpREUMpHg=";
    };
    aarch64-darwin = {
      url = "https://github.com/agentgateway/agentgateway/releases/download/v${version}/agctl-darwin-arm64";
      hash = "sha256-tHT7AxI6TEB+01E8kKCb98267LlXltvM6wOlcBwM/18=";
    };
  };

  source =
    sources.${stdenvNoCC.hostPlatform.system}
      or (throw "agctl: unsupported system ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  pname = "agctl";
  inherit version;

  src = fetchurl { inherit (source) url hash; };

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/agctl
    runHook postInstall
  '';

  meta = {
    description = "CLI for agentgateway";
    homepage = "https://agentgateway.dev";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "agctl";
    platforms = builtins.attrNames sources;
  };
}
