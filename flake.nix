{
  description = "A very basic flake";
  nixConfig = {
    extra-substituters = [
      "https://noctalia.cachix.org"
      "https://nix-amd-ai.cachix.org"
    ];
    extra-trusted-public-keys = [
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "nix-amd-ai.cachix.org-1:F4OU4vw/lV2oiG6SBHZ+nqjl4EFJuqI4X9A7pvaBmhQ="
    ];
  };

  inputs = {
    # home-manager and stylix track the matching release-26.11 branches.
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.2611";
    unstable.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # ASUS Zenbook A16 (Snapdragon X2 Elite, "Glymur") support: hardware
    # module, lab harness, observer host. Its nixpkgs is
    # deliberately not followed: earl's kernel is built with that pin
    # (hardware.asus-zenbook-a16.kernel.pkgs), so it stays the tested kernel
    # across bumps of this flake's nixpkgs.
    glymur-flake.url = "github:burk3/glymur-flake";
    # ni-howdy, IR face login on libcamera (Rust), for earl.
    ni-howdy = {
      url = "github:burk3/ni-howdy";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Native arm64 Steam client (earl; x86 Steam needs FEX/box64 there).
    steam-aarch64 = {
      url = "github:kossLAN/steam-aarch64-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # earl uses the Battle.net launcher package directly.
    battlenet-umu = {
      url = "github:jacobjdowning/battlenet-umu";
      flake = false;
    };

    # upstream is unmaintained (README call for maintainers); github:anntnzrb/snowfall-lib is the active fork
    snowfall-lib = {
      url = "github:snowfallorg/lib";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # upstream stalled 2026-08-04 and breaks on 26.11 (libdisplay-info_0_2
    # removed); sodiboo/niri-flake#1853 carries the fix. Back to upstream once merged.
    niri.url = "github:bugeats/niri-flake/update-libdisplay-info";
    spotifast.url = "github:crmne/spotifast";
    programsdb = {
      url = "github:wamserma/flake-programs-sqlite";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.1.0";
      # Optional but recommended to limit the size of your system closure.
      inputs.nixpkgs.follows = "nixpkgs";
    };
    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/*";
    # Hydra's evaluator, built against Determinate Nix so Hydra evaluates the
    # way the CLI does (lazy trees included). Deliberately not following
    # determinate's nix: the fork is released a little behind Determinate Nix
    # and does not evaluate against a newer nix-src.
    nix-eval-jobs.url = "https://flakehub.com/f/DeterminateSystems/nix-eval-jobs/*";
    stylix = {
      url = "github:nix-community/stylix/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    system76-scheduler-niri = {
      url = "github:Kirottu/system76-scheduler-niri";
      inputs.nixpkgs.follows = "unstable";
    };
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    # Neovim configured through modules, for t11s.neovim.flavor = "nvf".
    # Use the release branch that matches our nixpkgs release.
    nvf = {
      url = "github:NotAShelf/nvf/release/26.12";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    systemctl-toggle = {
      url = "github:burk3/systemctl-toggle";
      inputs.nixpkgs.follows = "unstable";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mikrotik-exporter = {
      url = "github:burk3/mikrotik-exporter";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Keeps its own nixpkgs so the exporter comes prebuilt from burk3.cachix.org.
    nix-exporter.url = "https://flakehub.com/f/burk3/nix-exporter/0.0";
    nix-amd-ai.url = "github:noamsto/nix-amd-ai";
    # claude-code for the flake update bot. Keeps its own nixpkgs so its builds
    # come from cache.numtide.com.
    llm-agents.url = "github:numtide/llm-agents.nix";
    tuigreet = {
      url = "github:tuigreet/tuigreet";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Orange Pi 6 Plus (CIX CD8180): vendor kernel, firmware and board module, for swaine
    nixos-cix-cd8180 = {
      url = "github:i-am-logger/nixos-cix-cd8180";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs:
    let
      # niri and stylix inject their home modules from the NixOS side only, so
      # standalone homeConfigurations (snowfall `format` "home") import them here.
      onlyOnHome =
        modules:
        {
          format ? "home",
          lib,
          ...
        }:
        {
          imports = lib.optionals (format == "home") modules;
        };
      flake = inputs.snowfall-lib.mkFlake {
        # You must provide our flake inputs to Snowfall Lib.
        inherit inputs;

        # The `src` must be the root of the flake. See configuration
        # in the next section for information on how you can move your
        # Nix files to a separate directory.
        src = ./.;

        snowfall.namespace = "t11s";

        overlays = with inputs; [
          # bare system string: the elaborated platform attrset re-enters the pkgs fixpoint
          (
            _final: prev:
            let
              inherit (prev.stdenv.hostPlatform) system;
            in
            {
              unstable = import inputs.unstable {
                inherit system;
                config.allowUnfree = true;
              };
              # nixpkgs still tracks apognu/tuigreet; upstream moved to the tuigreet org
              inherit (inputs.tuigreet.packages.${system}) tuigreet;
            }
          )
          systemctl-toggle.overlays.default
          niri.overlays.niri
        ];
        alias = {
          shells.default = "nix-dev";
        };

        homes.modules = with inputs; [
          noctalia.homeModules.default
          agenix.homeManagerModules.default
          nvf.homeModules.default
          (onlyOnHome [
            niri.homeModules.config
            niri.homeModules.stylix
            stylix.homeModules.stylix
          ])
        ];
        homes.users."burke@freddie-kane".modules = with inputs; [
          system76-scheduler-niri.homeModules.default
        ];

        systems.modules.nixos = with inputs; [
          determinate.nixosModules.default
          stylix.nixosModules.stylix
          lanzaboote.nixosModules.lanzaboote
          niri.nixosModules.niri
          programsdb.nixosModules.programs-sqlite
          agenix.nixosModules.default
        ];
        systems.hosts.lofty305-wsl-nixos.modules = with inputs; [
          nixos-wsl.nixosModules.default
        ];
        systems.hosts.juicy-j.modules = with inputs; [
          nix-exporter.nixosModules.default
        ];
        # earl, the ASUS Zenbook A16: glymur-flake's hardware module and
        # its lab harness (boot counting, serial console, heartbeat,
        # observability, a16-snap, bench), native arm64 Steam, and
        # ni-howdy (IR face login).
        systems.hosts.earl.modules = with inputs; [
          glymur-flake.nixosModules.default
          glymur-flake.nixosModules.lab
          steam-aarch64.nixosModules.default
          ni-howdy.nixosModules.default
        ];
        systems.hosts.swaine.modules = with inputs; [
          nix-exporter.nixosModules.default
        ];

        outputs-builder = channels: { formatter = channels.nixpkgs.nixfmt-tree; };

        channels-config = {
          # Allow unfree packages.
          allowUnfree = true;
        };
      };
    in
    flake
    // {
      hydraJobs = {
        nixos = inputs.nixpkgs.lib.mapAttrs (
          _: cfg: cfg.config.system.build.toplevel
        ) flake.nixosConfigurations;
        # x86_64-linux only: that is the one platform Hydra has a builder for
        devShell = {
          inherit (flake.devShells.x86_64-linux) default;
        };
      };
    };
}
