{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.t11s.guiCommon;
in
{
  options.t11s.guiCommon = {
    enable = mkEnableOption "enable common gui apps/configs";
  };
  config = mkIf cfg.enable {
    home.packages = with pkgs; [
      vscode.fhs
      legcord
      (
        if stdenv.hostPlatform.system == "aarch64-linux" then
          inputs.spotifast.packages.${stdenv.hostPlatform.system}.default
        else
          spotify
      )
      playerctl
      pinta
      remmina
      brogue-ce
      # fonts
      monoid
      victor-mono
    ];

    programs.imv.enable = true;
    programs.mpv.enable = true;
    programs.zathura.enable = true;

    # colours only: the fonts and size are set below, and stylix would add to them
    stylix.targets.ghostty = {
      enable = true;
      fonts.enable = false;
      opacity.enable = false;
    };
    programs.ghostty = {
      enable = true;
      enableZshIntegration = true;
      enableBashIntegration = true;
      settings = {
        window-decoration = false;
        cursor-style = "block";
        font-family = [
          "Victor Mono"
          "Iosevka"
        ];
        font-size = 8;
        # Potentially good light themes; (bws) means black and white are swapped in numbered colors
        # - Material
        # - iceberg-light (bws)
        # - nord-light - not enough contrast
        # - ayu_light - very bright, maybe not enough contrast
        # - catppuccin-latte - very grey black and whites might be good
        # - NvimLight
        # - rose-pine-dawn (bws)
        # - seoulbones_light (bws)
      };
    };
  };
}
