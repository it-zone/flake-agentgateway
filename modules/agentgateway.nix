{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.agentgateway;

  yaml = pkgs.formats.yaml { };

  settingsFile = yaml.generate "agentgateway.yaml" cfg.settings;

  # Precedence: an explicit configFile wins, then generated settings, then
  # the writable configuration in dataDir (seeded on first start).
  managedConfig = cfg.configFile != null || cfg.settings != { };

  effectiveConfigFile =
    if cfg.configFile != null then
      cfg.configFile
    else if cfg.settings != { } then
      settingsFile
    else
      cfg.configPath;

  defaultConfig = yaml.generate "agentgateway-default.yaml" {
    config.database.url = "sqlite://${cfg.dataDir}/data.db";
    gateways.default.port = 4000;
    ui.gateways = "default";
  };

  initConfig = pkgs.writeShellScript "agentgateway-init-config" ''
    set -eu
    if [ ! -e ${lib.escapeShellArg cfg.configPath} ]; then
      ${pkgs.coreutils}/bin/install -D -m 0600 ${defaultConfig} ${lib.escapeShellArg cfg.configPath}
    fi
  '';

  args = [
    (lib.getExe cfg.package)
    "-f"
    (toString effectiveConfigFile)
  ]
  ++ cfg.extraArgs;
in
{
  options.services.agentgateway = {
    enable = lib.mkEnableOption "agentgateway, an agentic proxy for AI agents and MCP servers";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../pkgs/agentgateway.nix { };
      defaultText = lib.literalMD "the `agentgateway` package from this flake";
      description = "The agentgateway package to run.";
    };

    settings = lib.mkOption {
      type = yaml.type;
      default = { };
      example = lib.literalExpression ''
        {
          gateways.default.port = 4000;
          ui.gateways = "default";
        }
      '';
      description = ''
        agentgateway configuration, rendered to YAML and passed with `-f`.
        See https://agentgateway.dev/docs/standalone/latest/documentation/configuration/overview/
        for the available sections (`config`, `gateways`, `routes`, `llm`, `mcp`, `ui`, ...).

        If this is left empty and {option}`configFile` is unset, the service
        runs from {option}`configPath`, a writable file in {option}`dataDir`
        that is seeded with a minimal default configuration on first start and
        can then be edited through the UI.
      '';
    };

    configFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to an existing agentgateway configuration file. Takes precedence
        over {option}`settings`.

        Note that the agentgateway UI writes configuration changes back to this
        file, so a read-only path (such as one in the Nix store) breaks editing
        from the UI.
      '';
    };

    configPath = lib.mkOption {
      type = lib.types.str;
      default = "${cfg.dataDir}/config.yaml";
      defaultText = lib.literalExpression ''"''${config.services.agentgateway.dataDir}/config.yaml"'';
      description = ''
        Writable configuration file used when neither {option}`settings` nor
        {option}`configFile` is set. It is created with a minimal default
        configuration if it does not exist yet.
      '';
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        OPENAI_API_KEY = "sk-...";
      };
      description = ''
        Environment variables for the service, for example provider API keys
        or `SESSION_KEY`.
      '';
    };

    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      example = "/run/secrets/agentgateway.env";
      description = ''
        File with `KEY=value` lines loaded into the service environment. Use
        this for secrets instead of {option}`environment`.
      '';
    };

    dynamicUser = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Run the service as a systemd dynamic user. When enabled,
        {option}`user` and {option}`group` are ignored, and
        {option}`dataDir` must be a direct child of `/var/lib` so it can be
        managed with `StateDirectory`. Disable this if the service needs a
        stable UID/GID or extra group memberships.
      '';
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "agentgateway";
      description = "User the service runs as when {option}`dynamicUser` is disabled.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "agentgateway";
      description = "Group the service runs as when {option}`dynamicUser` is disabled.";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/agentgateway";
      description = ''
        Directory for state: `HOME`, the SQLite request log and, by default,
        the writable configuration file ({option}`configPath`).
      '';
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "--validate-only" ];
      description = "Extra command-line arguments passed to agentgateway.";
    };

    ports = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [ 4000 ];
      description = ''
        TCP ports to open in the firewall when {option}`openFirewall` is
        enabled. This does not configure agentgateway itself; match it to the
        gateway ports in your configuration. The admin UI (15000) and the
        stats/readiness ports (15020/15021) listen on localhost and normally do
        not need opening.
      '';
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open {option}`ports` in the firewall.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !(cfg.configFile != null && cfg.settings != { });
        message = "services.agentgateway: set either `settings` or `configFile`, not both.";
      }
      {
        assertion = !cfg.dynamicUser || builtins.dirOf cfg.dataDir == "/var/lib";
        message = "services.agentgateway: with `dynamicUser` enabled, `dataDir` must be a direct child of /var/lib (for StateDirectory).";
      }
    ];

    users.users = lib.optionalAttrs (!cfg.dynamicUser) {
      ${cfg.user} = {
        isSystemUser = true;
        group = cfg.group;
        home = cfg.dataDir;
        description = "agentgateway service user";
      };
    };

    users.groups = lib.optionalAttrs (!cfg.dynamicUser) {
      ${cfg.group} = { };
    };

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall cfg.ports;

    systemd.tmpfiles.rules = lib.optionals (!cfg.dynamicUser) [
      "d ${cfg.dataDir} 0750 ${cfg.user} ${cfg.group} -"
    ];

    systemd.services.agentgateway = {
      description = "agentgateway agentic proxy";
      documentation = [ "https://agentgateway.dev/docs/standalone/latest/" ];
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];

      environment = cfg.environment // {
        HOME = cfg.dataDir;
      };

      serviceConfig = {
        ExecStart = lib.escapeShellArgs args;
        WorkingDirectory = cfg.dataDir;
        Restart = "on-failure";
        RestartSec = 3;
        UMask = "0077";

        # agentgateway listens on unprivileged ports by default, but a custom
        # configuration may bind below 1024.
        AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
        CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];

        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        ProtectHostname = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        RestrictNamespaces = true;
        LockPersonality = true;
        ReadWritePaths = [ cfg.dataDir ];
      }
      // lib.optionalAttrs cfg.dynamicUser {
        DynamicUser = true;
        StateDirectory = builtins.baseNameOf cfg.dataDir;
      }
      // lib.optionalAttrs (!cfg.dynamicUser) {
        User = cfg.user;
        Group = cfg.group;
      }
      // lib.optionalAttrs (!managedConfig) {
        ExecStartPre = initConfig;
      }
      // lib.optionalAttrs (cfg.environmentFile != null) {
        EnvironmentFile = cfg.environmentFile;
      };
    };
  };
}
