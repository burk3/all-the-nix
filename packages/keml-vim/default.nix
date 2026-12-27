{
  lib,
  vimUtils,
  neovim-unwrapped,
  vim,
}:

# Vim/Neovim filetype for *.keml: plain-text mails written for git send-email.
# It builds on Vim's own mail filetype; doc/keml.txt says what differs and why.
# The tests run in both editors.
vimUtils.buildVimPlugin {
  pname = "keml-vim";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.difference ./. ./default.nix;
  };

  doCheck = true;
  nativeCheckInputs = [
    neovim-unwrapped
    vim
  ];
  checkPhase = ''
    runHook preCheck
    HOME=$TMPDIR bash tests/run.sh
    runHook postCheck
  '';

  meta = {
    description = "Filetype for kernel mails sent with git send-email (*.keml)";
    platforms = lib.platforms.all;
  };
}
