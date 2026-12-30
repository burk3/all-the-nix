{
  inputs,
  pkgs,
  lib,
  config,
  ...
}:
let
  # noctalia steps through the device's levels but stops at the top; wrap to
  # off there.
  kbdBacklightCycle = pkgs.writeShellApplication {
    name = "kbd-backlight-cycle";
    runtimeInputs = [
      pkgs.brightnessctl
      config.programs.noctalia.package
    ];
    text = ''
      dev='asus::kbd_backlight'
      cur=$(brightnessctl -d "$dev" get)
      max=$(brightnessctl -d "$dev" max)
      if [ "$cur" -ge "$max" ]; then
        noctalia msg keyboard-backlight-set 0
      else
        noctalia msg keyboard-backlight-up
      fi
    '';
  };
in
{
  imports = [ ./wow.nix ];

  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home.username = "burke";
  home.homeDirectory = "/home/burke";

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  t11s = {
    enable = true;
    personal.enable = true;
    personal.kernel-mail.enable = true;
    guiCommon.enable = true;
    neovim = {
      enable = true;
      flavor = "nvf";
    };
    shell.enable = true;
    git.enable = true;
    eternal-terminal.enable = true;
    desktop = {
      enable = true;
      compositor.niri.enable = true;
      # pick the session in tuigreet (Ctrl-S / F3); the system side is already
      # enabled in modules/nixos/base
      compositor.hyprland.enable = true;
      launcher = "noctalia";
      bluetoothSupport.enable = true;
      networkManager.enable = true;
      services.gnome-keyring.enable = true;
      noctalia.pinnedApps = [ "firefox" ];
    };
    helix.enable = true;
    et-ghostty = {
      enable = true;
      desktopEntries.enable = true;
      profiles = {
        juicy-j.host = "juicy-j.dab-ling.ts.net";
        juicy-j.settings.theme = "Birds Of Paradise";
        bronson.host = "bronson.dab-ling.ts.net";
        bronson.settings.theme = "Tomorrow Night Eighties";
      };
    };
  };

  programs.ghostty.package = pkgs.unstable.ghostty;

  stylix.autoEnable = true;
  # t11s.desktop's hyprland module sets its own decoration colours
  stylix.targets.hyprland.enable = false;

  # Firefox itself comes from the NixOS base module; home-manager only manages
  # the existing profile (in ~/.config/mozilla/firefox, the 26.05+ default) so
  # stylix can theme it: fonts, reader mode, and the UI through Firefox Color.
  programs.firefox = {
    enable = true;
    package = null;
    profiles.default = {
      id = 0;
      isDefault = true;
      path = "1zi4l0lh.default";
      # stylix sets Firefox Color's settings, which home-manager only writes when forced
      extensions.force = true;
      # extensions installed from outside the browser start disabled otherwise
      settings."extensions.autoDisableScopes" = 0;
    };
  };
  stylix.targets.firefox = {
    profileNames = [ "default" ];
    colorTheme.enable = true;
  };
  stylix.base16Scheme = "${inputs.stylix.inputs.tinted-schemes}/base16/atelier-lakeside.yaml";
  # Use Charcoal Light instead of guiCommon's shared Ghostty theme.
  programs.ghostty.settings.theme = lib.mkForce "stylix";
  # noctalia's wallpaper comes from stylix.image
  stylix.image = pkgs.fetchurl {
    url = "https://w.wallhaven.cc/full/6l/wallhaven-6lpr2x.png";
    hash = "sha256-FM027GAkWaxwBUgbdaUc7NkI23Z7S4X4C5IdEtxDWs4=";
  };
  stylix.fonts = {
    sansSerif = {
      package = pkgs.inter;
      name = "Inter";
    };
    serif = {
      package = pkgs.ibm-plex;
      name = "IBM Plex Serif";
    };
    monospace = {
      package = pkgs.victor-mono;
      name = "Victor Mono";
    };
    emoji = {
      package = pkgs.noto-fonts-emoji-blob-bin;
      name = "Blobmoji";
    };
  };
  # Face unlock on the lock screen: noctalia runs its PAM stack ("login",
  # where earl has pam_ni_howdy) only on Enter, and only with a password
  # typed unless this is on. With it, Enter on the empty field tries the
  # face (then fails over to typing the password as before).
  programs.noctalia.settings.lockscreen.allow_empty_password = true;
  # noctalia schedules day/night off `[location]`, which the desktop module sets
  programs.noctalia.settings.nightlight = {
    enabled = true;
    temperature_night = 3000;
    temperature_day = 6500;
  };
  programs.niri.settings.binds."XF86AudioMedia" = {
    allow-when-locked = true;
    action.spawn = [
      "${lib.getExe config.programs.noctalia.package}"
      "msg"
      "nightlight-toggle"
    ];
  };

  # The keyboard backlight key sends XF86KbdLightOnOff: step the backlight
  # (hid-asus, levels 0-3) up one level, wrapping to off.
  programs.niri.settings.binds."XF86KbdLightOnOff" = {
    allow-when-locked = true;
    action.spawn = [ (lib.getExe kbdBacklightCycle) ];
  };
  wayland.windowManager.hyprland.extraConfig = ''
    hl.bind("XF86KbdLightOnOff", hl.dsp.exec_cmd("${lib.getExe kbdBacklightCycle}"), { locked = true })
  '';

  # The panel advertises HDR but msm has no HDR metadata or colorspace
  # property, so auto-HDR sends PQ to a panel still in SDR (muted colours).
  wayland.windowManager.hyprland.settings.config.render.cm_auto_hdr = 0;

  home.packages = with pkgs; [
    mcomix
    kubectl
    brogue-ce
    # GNOME Camera: the RGB webcam through PipeWire's libcamera camera node
    # (the camera portal); no camera app comes with niri/Hyprland.
    snapshot
    herdr-desktop
  ];

  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes.
  #
  # You should not change this value, even if you update Home Manager. If you do
  # want to update the value, then make sure to first check the Home Manager
  # release notes.
  home.stateVersion = "26.05"; # Please read the comment before changing.


}
