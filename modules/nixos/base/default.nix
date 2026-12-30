# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.t11s;
  isWsl = cfg.systemType == "wsl";
  hasScreen = (cfg.systemType == "workstation") || (cfg.systemType == "laptop");

  homeStylix = config.home-manager.users.${cfg.mainUser.name}.stylix;
  # mirrors stylix's own copyModules list, in the opposite direction
  stylixFollowsHome = map (lib.splitString ".") [
    "base16Scheme"
    "cursor"
    "fonts.emoji"
    "fonts.monospace"
    "fonts.sansSerif"
    "fonts.serif"
    "fonts.sizes.applications"
    "fonts.sizes.desktop"
    "fonts.sizes.popups"
    "fonts.sizes.terminal"
    "icons"
    "image"
    "imageScalingMode"
    "opacity.applications"
    "opacity.desktop"
    "opacity.popups"
    "opacity.terminal"
    "override"
    "polarity"
  ];
in
with lib;
{
  options.t11s = with types; {
    enable = mkEnableOption "standard t11s host stuff";
    mainUser.name = mkOption {
      type = str;
      description = "main user of these systems. account will be created and be trusted user";
    };
    mainUser.description = mkOption {
      type = str;
      default = "";
      description = "Description of the main user";
    };
    resolved1111 = mkOption {
      type = bool;
      default = true;
      description = "Enable resolvd and use 1.1.1.1 as fallback";
    };
    privateNet = mkOption {
      type = bool;
      default = true;
      description = "Is the network this thing is connected to probably private?";
    };
    systemType = mkOption {
      type = enum [
        "laptop"
        "workstation"
        "wsl"
        "server"
      ];
      description = "what kinda box is it?";
    };
  };
  config = mkIf cfg.enable {
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
      "parallel-eval"
      "pipe-operators"
    ];
    nix.extraOptions = ''
      eval-cores = 0 # Evaluate across all cores
      builders-use-substitutes = true
      lazy-trees = true
      download-buffer-size = 134217728
    '';

    # Allow unfree packages
    nix.settings.trusted-users = [ cfg.mainUser.name ];
    nixpkgs.config.allowUnfree = true;

    # enable tpm2 and some features
    security.tpm2 = mkIf (!isWsl) {
      enable = true;
      pkcs11.enable = true;
      tctiEnvironment.enable = true;
    };

    # Bootloader.
    boot = mkIf (!isWsl) {
      # "Silent Boot" where someone watches the screen; headless boxes keep
      # warnings on the console for whoever plugs in to debug them
      consoleLogLevel = if hasScreen then 0 else 4;
      # Hide the OS choice for bootloaders.
      # It's still possible to open the bootloader list by pressing any key
      # It will just not appear on screen unless a key is pressed
      loader.timeout = mkDefault 2;
      kernelModules = optional hasScreen "ntsync"; # for wine/proton!
    };

    # lets try resolved for dns stuff?
    services.resolved = mkIf ((!isWsl) || cfg.resolved1111) {
      enable = true;
      settings.Resolve.MulticastDNS = mkIf cfg.privateNet "no";
      settings.Resolve.FallbackDNS = [
        "1.1.1.1#one.one.one.one"
        "1.0.0.1#one.one.one.one"
      ];
    };

    # TIME SYNC
    networking.timeServers = [
      "time1.facebook.com"
      "time2.facebook.com"
      "time3.facebook.com"
      "time4.facebook.com"
      "time5.facebook.com"
    ];
    # default is timesyncd which is probably fine

    # noctalia locks via the "login" PAM stack and drives fprintd itself over
    # D-Bus; pam_fprintd cannot share the sensor. Costs fingerprint at the TTY.
    security.pam.services.login.fprintAuth = false;
    services.fprintd.enable = cfg.systemType == "laptop";

    # virty bois
    virtualisation.podman = {
      enable = !isWsl;
      dockerCompat = true;
    };
    virtualisation.containers = mkIf (!isWsl) {
      enable = true;
      containersConf.settings = {
        engine.compose_warning_logs = false;
      };
    };

    # tailscale
    services.tailscale.enable = !isWsl;

    # Select internationalisation properties.
    i18n.defaultLocale = "en_US.UTF-8";

    i18n.extraLocaleSettings = {
      LC_ADDRESS = "en_US.UTF-8";
      LC_IDENTIFICATION = "en_US.UTF-8";
      LC_MEASUREMENT = "en_US.UTF-8";
      LC_MONETARY = "en_US.UTF-8";
      LC_NAME = "en_US.UTF-8";
      LC_NUMERIC = "en_US.UTF-8";
      LC_PAPER = "en_US.UTF-8";
      LC_TELEPHONE = "en_US.UTF-8";
      LC_TIME = "en_GB.UTF-8";
    };

    # fix command-not-found dbpath for flakes
    #environment.etc."programs.sqlite".source = programsdb.packages.${pkgs.system}.programs-sqlite;
    #programs.command-not-found.dbPath = "/etc/programs.sqlite";
    programs.command-not-found.enable = true;

    # Enable the X11 windowing system.
    services.xserver.enable = hasScreen;

    # Display manager: greetd + tuigreet. A console greeter with no compositor of
    # its own, so it sidesteps the Wayland-greeter breakage that both GDM (gnome-
    # session PATH, nixpkgs#523332) and SDDM (qt5 lib / weston) hit on 26.05.
    # Sessions come from the aggregated sessionData dir so niri, gnome, and
    # hyprland (+uwsm) all appear in the picker (Ctrl-S / F3 to switch).
    t11s.tuigreet = mkIf hasScreen {
      enable = true;
      # plain Hyprland never reaches graphical-session.target, so noctalia would
      # not start under it. Its uwsm entry stays.
      hiddenSessions = [ "hyprland.desktop" ];
      settings = {
        display.show_time = true;
        remember = {
          username = true;
          session = true;
        };
        secret.mode = "characters";
      };
    };

    # lets add hyprland in there as well, why the fuck not
    programs.hyprland = {
      enable = hasScreen;
      withUWSM = true;
    };
    programs.uwsm.enable = hasScreen;
    # s-t-c stops changed user units; stopping these ends the running session.
    # Force env empty so the drop-in doesn't clobber the compositor's PATH.
    systemd.user.services = mkIf hasScreen (
      genAttrs [ "wayland-session-bindpid@" "wayland-wm@" "wayland-wm-env@" ] (_: {
        restartIfChanged = false;
        environment = mkForce { };
      })
      // {
        # niri-flake's polkit-kde agent hangs off niri.service, so it only ran
        # in the bare niri.desktop session. noctalia's built-in agent covers
        # every session; only one agent can register per session.
        niri-flake-polkit.enable = false;
      }
    );
    programs.iio-hyprland.enable = hasScreen;

    # niri compositor
    programs.niri.enable = hasScreen;
    programs.niri.package = pkgs.niri-unstable;
    niri-flake.cache.enable = hasScreen;

    # niri-flake only ships a bare `niri.desktop`, whose niri-session emits an
    # import-environment deprecation warning at login. uwsm session instead --
    # but its niri plugin does not wait on NIRI_SOCKET, hence `uwsm finalize`
    # in the niri home module.
    programs.uwsm.waylandCompositors = mkIf hasScreen {
      niri = {
        prettyName = "Niri";
        comment = "A scrollable-tiling Wayland compositor";
        binPath = "${config.programs.niri.package}/bin/niri";
      };
    };

    # nixpkgs' ibus autostart entry is NotShowIn=GNOME;KDE; -- both start ibus
    # themselves. Niri is not on that list, so it autostarts and warns.
    systemd.user.units = mkIf (config.i18n.inputMethod.type == "ibus") {
      "app-ibus\\x2ddaemon@autostart.service".enable = false;
    };

    # Configure keymap in X11
    services.xserver.xkb = {
      layout = "us";
      variant = "";
    };

    # Enable CUPS to print documents.
    services.printing.enable = mkIf hasScreen true;

    # gvfs: smb:// (and other network) mounts for nautilus and `gio mount`;
    # saved credentials go to gnome-keyring.
    services.gvfs.enable = hasScreen;

    # mdns for discovery!
    services.avahi = mkIf ((!isWsl) && cfg.privateNet) {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
      settings.publish = {
        disable-publishing = false;
        publish-addresses = true;
        publish-workstation = hasScreen;
      };
    };

    hardware.bluetooth = mkIf hasScreen {
      enable = true; # enables support for Bluetooth
      powerOnBoot = true; # powers up the default Bluetooth controller on boot
      settings.General.Enable = "Source,Sink,Media,Socket";
    };

    hardware.keyboard.qmk.enable = hasScreen;

    # Enable sound with pipewire.
    services.pulseaudio.enable = false;
    security.rtkit.enable = mkIf hasScreen true;
    services.pipewire = mkIf hasScreen {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
      # If you want to use JACK applications, uncomment this
      #jack.enable = true;

      # use the example session manager (no others are packaged yet so this is enabled by default,
      # no need to redefine it in your config for now)
      #media-session.enable = true;
      wireplumber.extraConfig.bluetoothEnhancements = {
        "monitor.bluez.properties" = {
          "bluez5.enable-sbc-xq" = true;
          "bluez5.enable-msbc" = true;
          "bluez5.enable-hw-volume" = true;
          "bluez5.roles" = [
            "hsp_hs"
            "hsp_ag"
            "hfp_hf"
            "hfp_ag"
            "a2dp_sink"
            "a2dp_source"
            "bap_sink"
            "bap_source"
          ];
        };
      };
    };

    # Enable touchpad support (enabled default in most desktopManager).
    # services.xserver.libinput.enable = true;

    services.fwupd.enable = !isWsl;

    # so far needed for zsh.
    environment.pathsToLink = [ "/share/zsh" ];

    # add zsh to /etc/shells
    environment.shells = with pkgs; [ zsh ];
    # Prevent the new user dialog in zsh
    #system.userActivationScripts.zshrc = "touch .zshrc";

    # Define a user account. Don't forget to set a password with ‘passwd’.
    users.users.${cfg.mainUser.name} = {
      isNormalUser = true;
      inherit (cfg.mainUser) description;
      shell = pkgs.zsh;
      extraGroups = [
        "docker"
        "podman"
        "libvirtd"
        "networkmanager"
        "wheel"
        "dialout"
        "tss"
      ]
      ++ (lib.optionals hasScreen [
        "audio"
        "video"
      ]);
    };

    # zsh
    programs.zsh.enable = true;

    # home-manager writes dconf settings on every host (stylix's gtk/gnome
    # targets among them), and activation fails without the dconf D-Bus
    # service. Desktops get it from their compositor; servers would not.
    programs.dconf.enable = true;

    # home.packages go into the system closure (/etc/profiles/per-user/<user>)
    # instead of a nix-env profile built at activation. That nix-env step
    # queried the substituters, so home-manager-<user> failed at boot when it
    # ran before DNS was up (swaine, 2026-11-21). Packages installed by hand
    # with `nix profile install` stay in ~/.nix-profile.
    home-manager.useUserPackages = true;

    # Install firefox.
    programs.firefox.enable = hasScreen;

    # The Editor
    programs.neovim = {
      enable = true;
      defaultEditor = true;
      vimAlias = true;
    };

    # more stuff for everyone
    programs.git.enable = true;
    # mkDefault so non-gaming workstations (e.g. juicy-j) can opt out with a
    # plain `programs.steam.enable = false;`. Steam pulls the full 32-bit stack.
    programs.steam.enable = mkDefault hasScreen;

    # mullvad vpn?
    services.mullvad-vpn = mkIf hasScreen {
      enable = true;
      gui.enable = true;
    };

    # List packages installed in system profile. To search, run:
    # $ nix search wget
    environment.systemPackages =
      with pkgs;
      [
        nix-tree
        curl
        wget
        file
        htop
        iotop
        killall
        dig
        jq
        picocom
        tcpdump
        pciutils
        ethtool
        usbutils
        ghostty.terminfo # just the xterm-ghostty entry, for ssh/et in from ghostty
      ]
      ++ optionals hasScreen [
        wooting-udev-rules
        wootility
        google-chrome
        adwaita-icon-theme
        fluent-gtk-theme
        fluent-icon-theme
        mission-center
        nautilus
        file-roller
      ]
      ++ optionals (!isWsl) [
        podman-compose
        sbctl
      ];

    fonts.enableDefaultPackages = hasScreen;

    # hint Electron apps to use Wayland:
    environment.sessionVariables.NIXOS_OZONE_WL = "1";

    # for some node stuff I guess
    programs.nix-ld.enable = true;

    programs.wireshark.enable = hasScreen;

    # Some programs need SUID wrappers, can be configured further or are
    # started in user sessions.
    # programs.mtr.enable = true;
    # programs.gnupg.agent = {
    #   enable = true;
    #   enableSSHSupport = true;
    # };

    # List services that you want to enable:

    # Enable the OpenSSH daemon.
    # services.openssh.enable = true;

    services.gnome.gcr-ssh-agent.enable = true;

    # stylix is configured per-home so standalone homeConfigurations get themed
    # too; the system follows the main user instead of the usual other way round.
    stylix = mkMerge (
      [
        {
          enable = mkDefault true;
          # not derived from home: it gates stylix.overlays, and pulling it from
          # the home config would cycle through nixpkgs.overlays -> pkgs
          autoEnable = mkDefault false;
          # the system-to-home copy would close a cycle with the lines below
          homeManagerIntegration.followSystem = false;
        }
      ]
      ++ map (path: setAttrByPath path (mkDefault (getAttrFromPath path homeStylix))) stylixFollowsHome
    );
  };
}
