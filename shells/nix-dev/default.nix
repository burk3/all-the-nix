{
  pkgs,
  mkShell,
  inputs,
  ...
}:
mkShell {
  packages = with pkgs; [
    cachix
    niv
    nil
    nixfmt
    nixfmt-tree
    statix
    # vulnix
    inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
