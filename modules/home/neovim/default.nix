{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.t11s.neovim;
in
with lib;
{
  imports = [ ./nvf.nix ];
  options.t11s.neovim = {
    enable = mkEnableOption "Enable neovim with the config";
    flavor = mkOption {
      type = types.enum [
        "classic"
        "nvf"
      ];
      default = "classic";
      description = ''
        Which configuration to use: `classic` is the hand-written one on
        home-manager's `programs.neovim`, `nvf` is built with nvf (./nvf.nix).
      '';
    };
    extraPlugins = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Plugins to load in either flavor.";
    };
  };
  config = mkIf (cfg.enable && cfg.flavor == "classic") {
    programs.neovim = {
      enable = true;
      withPython3 = false;
      withRuby = false;
      defaultEditor = true;
      vimAlias = true;
      vimdiffAlias = true;
      plugins =
        with pkgs.vimPlugins;
        [
          gundo-vim
          nerdtree
          vim-surround
          {
            type = "viml";
            plugin = lightline-vim;
            config = "let g:lightline = {'colorscheme': 'rosepine_moon'}";
          }
          {
            type = "viml";
            plugin = rose-pine;
            config = "colorscheme rose-pine-moon";
          }
          vim-markdown
          nvim-treesitter.withAllGrammars
          vim-nix
          # {
          #   plugin = nvim-lspconfig;
          #   config = ''
          #     lua require'lspconfig'.nil_ls.setup{}
          #   '';
          # }
          haskell-tools-nvim
        ]
        ++ cfg.extraPlugins;
      extraConfig = ''
        " sane backspaces
        set backspace=2
        " sane tabs/indentation
        set ts=2
        set sw=2
        set expandtab
        set smartindent
        set autoindent
        " show all that whitespace by default
        set listchars=trail:·,precedes:«,extends:»,eol:↲,tab:⇥\
        " set list
        " i mostly use marker folds
        set foldmethod=marker

        lua << EOF
          vim.g.mapleader = ' '

          vim.diagnostic.config({ virtual_lines = { current_line = true } })

          vim.lsp.config['nil'] = {
            cmd = { '${pkgs.nil}/bin/nil' },
            filetypes = { 'nix' },
            root_markers = { 'flake.nix' },
          }
          vim.lsp.enable('nil')

          vim.keymap.set('n', '<leader>f', function()
            vim.lsp.buf.format({ async = false })
          end, { desc = 'Format buffer (LSP)' })

          vim.keymap.set('n', '<leader>d', function()
            if vim.diagnostic.config().virtual_lines then
              vim.diagnostic.config({ virtual_lines = false })
            else
              vim.diagnostic.config({ virtual_lines = { current_line = true } })
            end
          end, { desc = 'Toggle diagnostic virtual_lines' })

          vim.api.nvim_create_autocmd('BufWritePre', {
            pattern = { '*.hs', '*.lhs' },
            callback = function() vim.lsp.buf.format({ async = false }) end,
          })
        EOF
      '';
    };
  };
}
