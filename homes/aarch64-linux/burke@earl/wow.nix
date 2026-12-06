{
  inputs,
  pkgs,
  config,
  ...
}:
let
  battleNet =
    gameName: proton:
    pkgs.callPackage (inputs.battlenet-umu + "/umu/pkg.nix") {
      inherit gameName;
      bnetPrefix = "${config.xdg.dataHome}/battlenet-umu/prefix";
      proton-ge-bin = proton;
      umu-launcher = pkgs.umu-launcher.override {
        # UMU's default Steam runtime environment pulls in x86 multilib.
        steam = inputs.steam-aarch64.packages.aarch64-linux.default;
        extraProfile = ''
          if [ ! -x "$PROTONPATH/proton" ]; then
            echo "Battle.net could not find the selected Proton executable: $PROTONPATH/proton" >&2
            exit 1
          fi
        '';
      };
    };
in
{
  home.packages = [
    (battleNet "Battle.net" pkgs.t11s.proton-frame-fixes)
    # Stock Proton Experimental (ARM64), managed by Steam as app 4427310.
    (battleNet "Battle.net Stock" {
      steamcompattool = "${config.home.homeDirectory}/.local/share/Steam/steamapps/common/Proton Experimental (ARM64)";
    })
  ];
}
