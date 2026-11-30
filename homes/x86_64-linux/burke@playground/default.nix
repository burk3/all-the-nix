{ inputs, ... }:
{
  t11s = {
    enable = true;
    personal.enable = true;
    neovim.enable = true;
    shell.enable = true;
  };
  stylix.base16Scheme = "${inputs.stylix.inputs.tinted-schemes}/base16/equilibrium-light.yaml";
  home.stateVersion = "26.05";
}
