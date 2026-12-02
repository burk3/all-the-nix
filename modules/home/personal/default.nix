{
  config,
  lib,
  pkgs,
  ...
}:
# make this place feel just like home
let
  cfg = config.t11s.personal;
in
with lib;
{
  imports = [ ./kernel-mail.nix ];
  options.t11s.personal = with types; {
    enable = mkEnableOption "Enable my personal configuration";
  };
  config = lib.mkIf cfg.enable {
    # The home-manager manual builds an options.json whose declaration sites
    # leak nixpkgs store paths without context, warning on every eval.
    manual.manpages.enable = false;

    programs.git.settings = {
      user.name = "Burke Cates";
      user.email = "burke.cates@gmail.com";
    };

    programs.btop.enable = true;
    programs.bottom.enable = true;
    programs.bat.enable = true;
    programs.ripgrep.enable = true;
    programs.fd.enable = true;
    programs.nh.enable = true;
    programs.tmux = {
      enable = true;
      mouse = true;
    };

    home.packages = with pkgs; [
      cachix
      unzip
      nmap
      dig
      glow
      gh
      nix-output-monitor
    ];

    age.secrets."private-nix.conf" = {
      file = ../../../secrets/private-nix.conf.age;
      path = "/home/${config.home.username}/.config/nix/private-nix.conf";
    };
    nix.extraOptions = ''
      !include ${config.age.secrets."private-nix.conf".path}
    '';
    home.sessionPath = [ "$HOME/.local/bin" ];
  };
}
