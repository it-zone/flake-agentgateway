# flake-agentgateway

Nix packaging for [agentgateway](https://github.com/agentgateway/agentgateway),
an agentic proxy for AI agents and MCP servers, plus a NixOS module.

The package repackages the official static release binaries (`agentgateway`
and the `agctl` CLI) from GitHub releases for `x86_64-linux`,
`aarch64-linux` and `aarch64-darwin`.

## Usage

Add the flake as an input:

```nix
{
  inputs.agentgateway.url = "github:it-zone/flake-agentgateway";
}
```

### NixOS module

```nix
{
  imports = [ inputs.agentgateway.nixosModules.default ];

  services.agentgateway = {
    enable = true;
    openFirewall = true;
    settings = {
      gateways.default.port = 4000;
      ui.gateways = "default";
      llm = {
        models = [ ];
      };
    };
    environmentFile = "/run/secrets/agentgateway.env"; # API keys, SESSION_KEY, ...
  };
}
```

If `settings` is empty and no `configFile` is given, the service runs from
`services.agentgateway.configPath`
(`/var/lib/agentgateway/config.yaml`). It is seeded with a minimal default
configuration on first start and can then be edited through the UI on
`http://localhost:15000/ui`.

The UI writes changes back to the active configuration file. If you pass a
read-only `configFile` (for example from the Nix store), UI editing will fail;
prefer `settings` or a writable path in that case. The same applies to the
auto-generated session key: set `SESSION_KEY` (via `environment` or
`environmentFile`) when the configuration file is read-only.

By default the service runs as a systemd dynamic user. Set
`services.agentgateway.dynamicUser = false` to use the static `agentgateway`
user instead (for a stable UID/GID or extra group memberships). While the
dynamic user is enabled, `dataDir` must be a direct child of `/var/lib`.

### Package

```sh
nix build github:it-zone/flake-agentgateway#agentgateway
nix build github:it-zone/flake-agentgateway#agctl
```

Or via the overlay:

```nix
{
  nixpkgs.overlays = [ inputs.agentgateway.overlays.default ];
}
```

then `pkgs.agentgateway` and `pkgs.agctl` are available.

## Layout

- `flake.nix` – packages, overlay, NixOS module
- `pkgs/agentgateway.nix` – the gateway binary
- `pkgs/agctl.nix` – the CLI
- `modules/agentgateway.nix` – `services.agentgateway`
