{ inputs, pkgs, ... }:
{
  imports = [ ./ai.nix ];
  # saved lei searches of lore, notmuch-indexed (modules/home/lore-watch)
  t11s.loreWatch = {
    enable = true;
    ownAddresses = [ "burke.cates@gmail.com" ];
    searches = import ./lore-searches.nix;
  };

  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home.username = "burke";
  home.homeDirectory = "/home/burke";

  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes.
  #
  # You should not change this value, even if you update Home Manager. If you do
  # want to update the value, then make sure to first check the Home Manager
  # release notes.
  home.stateVersion = "24.11"; # Please read the comment before changing.

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  # Expire old generations under ~/.local/state/nix/profiles, which the
  # system-wide nix.gc (run as root) does not touch. Scheduled just before it.
  nix.gc = {
    automatic = true;
    dates = "Sun 02:30";
    options = "--delete-older-than 30d";
  };

  home.packages = [
    pkgs.herdr
    pkgs.herdr-core
  ];

  # the good stuff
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
    desktop = {
      enable = true;
      compositor.niri.enable = true;
      noctalia.barPosition = "left";
      bluetoothSupport.enable = true;
      services.gnome-keyring.enable = true;
    };
  };
  # same theme as the juicy-j et-ghostty profile on the other hosts
  stylix.base16Scheme = "${inputs.stylix.inputs.tinted-schemes}/base24/birds-of-paradise.yaml";
  stylix.targets.nvf.enable = true;
  stylix.image = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/rose-pine/wallpapers/refs/heads/main/generative/contour-line.png";
    hash = "sha256-8OQCXMy27IImp1Oc/X4i14/8k9XjuuU+6clh0rRcAQY=";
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
      package = pkgs.iosevka;
      name = "Iosevka";
    };
    emoji = {
      package = pkgs.noto-fonts-emoji-blob-bin;
      name = "Blobmoji";
    };
  };

  #services.home-manager.autoExpire

  dconf.settings = {
    "org/virt-manager/virt-manager/connections" = {
      autoconnect = [ "qemu:///system" ];
      uris = [ "qemu:///system" ];
    };
  };
}
