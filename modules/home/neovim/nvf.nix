{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.t11s.neovim;

  # Tools come from the project's dev shell (direnv). The small ones are also
  # appended to nvim's PATH as a fallback; these are too big for that.
  projectOnly = [
    "clang-tools"
    "go"
    "gopls"
    "gotools" # goimports
    "lldb"
    "marksman" # .NET runtime
    "powershell-editor-services"
    "python3" # debugpy, and it would stand in for a project's python3
    "rust-analyzer"
    "rustfmt" # all of rustc
  ];
  fallbackTools =
    config.programs.nvf.settings.vim.vendor.executables.tools
    |> map (tool: tool.package)
    |> lib.filter (package: !lib.elem (lib.getName package) projectOnly)
    |> lib.unique;
in
{
  config = lib.mkIf (cfg.enable && cfg.flavor == "nvf") {
    # nvf's vimAlias only covers `vim`
    home.shellAliases.vimdiff = "nvim -d";

    programs.nvf = {
      enable = true;
      defaultEditor = true;
      settings.vim = {
        startPlugins = cfg.extraPlugins;
        # look tools up on PATH instead of hardcoding store paths
        vendor.executables.enable = false;
        extraPackages = fallbackTools;
        viAlias = false;
        vimAlias = true;
        globals.mapleader = " ";
        lineNumberMode = "relNumber";
        options = {
          expandtab = true;
          shiftwidth = 4;
          tabstop = 4;
          ignorecase = true;
          smartcase = true;
          undofile = true;
          signcolumn = "yes";
          scrolloff = 8;
        };

        lsp = {
          enable = true;
          formatOnSave = false;
          servers = {
            # Kernel checkouts need compile_commands.json generated from the
            # configured build (scripts/clang-tools/gen_compile_commands.py).
            # For O= builds, point .clangd's CompileFlags.CompilationDatabase at
            # the output directory. Keep cross-compiler settings project-local.
            clangd.cmd = lib.mkForce [
              "clangd"
              "--background-index"
              "--completion-style=detailed"
              "--header-insertion=never"
            ];
            rust-analyzer.settings.rust-analyzer = {
              check.command = "clippy";
            };
            gopls.settings.gopls = {
              staticcheck = true;
              analyses.unusedparams = true;
            };
          };
        };

        languages = {
          enableTreesitter = true;
          enableFormat = true;
          enableDAP = true;
          nix = {
            enable = true;
            lsp.servers = [ "nixd" ];
            format.type = [ "nixfmt" ];
            extraDiagnostics.enable = true; # statix and deadnix
          };
          clang = {
            enable = true;
            cHeader = true;
          };
          rust = {
            enable = true;
            dap.debugger = [ "lldb" ]; # native aarch64 adapter, shared with C
            format.enable = true;
            extensions.crates-nvim.enable = true;
          };
          python = {
            enable = true;
            lsp.servers = [
              "ty"
              "ruff"
            ];
            format.type = [ "ruff" ];
          };
          go = {
            enable = true;
            format.enable = true;
            format.type = [
              "goimports"
              "gofumpt"
            ];
          };
          bash.enable = true;
          zsh.enable = true;
          fish.enable = true;
          powershell.enable = true;
          lua.enable = true;
          typescript.enable = true; # and javascript
          tsx.enable = true;
          html.enable = true;
          css.enable = true;
          json.enable = true;
          yaml.enable = true;
          toml.enable = true;
          markdown.enable = true;
          sql.enable = true;
          docker.enable = true;
          make.enable = true;
          cmake.enable = true;
        };

        autocomplete.blink-cmp.enable = true;
        snippets.luasnip.enable = true;
        treesitter.context = {
          enable = true;
          # its vim query doesn't match the packaged vim grammar, and errors
          setupOpts.on_attach = lib.generators.mkLuaInline ''
            function(buf) return vim.bo[buf].filetype ~= "vim" end
          '';
        };
        # Highlighting only: no nvf language module, or not worth its tools.
        # nvf always includes vim and vimdoc.
        treesitter.grammars = with pkgs.vimPlugins.nvim-treesitter.grammarPlugins; [
          erlang
          gleam
          haskell
          perl
          php
          pod
          java
          ruby
          zig
          diff
          gitcommit
          git_rebase
          ini
          ssh_config
          regex
          kconfig
          devicetree
        ];
        telescope.enable = true;
        binds.whichKey.enable = true;
        statusline.lualine.enable = true;
        git.gitsigns.enable = true;
        diagnostics = {
          enable = true;
          config.virtual_lines.current_line = true;
        };
        utility = {
          direnv.enable = true;
          oil-nvim.enable = true;
          surround.enable = true;
          undotree.enable = true;
        };
        debugger.nvim-dap.ui.enable = true;

        # Keep formatting explicit, especially for kernel patches. Conform uses
        # the checkout's .clang-format and falls back to LSP where appropriate.
        keymaps = [
          {
            key = "<leader>d";
            mode = "n";
            action = ''
              function()
                if vim.diagnostic.config().virtual_lines then
                  vim.diagnostic.config({ virtual_lines = false })
                else
                  vim.diagnostic.config({ virtual_lines = { current_line = true } })
                end
              end
            '';
            lua = true;
            desc = "Toggle diagnostic virtual lines";
          }
          {
            key = "<leader>u";
            mode = "n";
            action = "<cmd>UndotreeToggle<CR>";
            desc = "Toggle undo history";
          }
          {
            key = "<leader>cf";
            mode = [
              "n"
              "v"
            ];
            action = "function() require('conform').format({ lsp_format = 'fallback' }) end";
            lua = true;
            desc = "Format buffer or selection";
          }
          {
            key = "-";
            mode = "n";
            action = "<cmd>Oil<CR>";
            desc = "Edit parent directory";
          }
        ];

        # direnv.vim loads the environment after the first buffer has already
        # looked for its servers, so look again. direnv can also restore a PATH
        # from before nvim's wrapper added the fallback tools; put them back.
        luaConfigRC.direnv-tools = ''
          vim.api.nvim_create_autocmd("User", {
            pattern = "DirenvLoaded",
            callback = function()
              local fallback = "${lib.makeBinPath fallbackTools}"
              if not vim.env.PATH:find(fallback, 1, true) then
                vim.env.PATH = vim.env.PATH .. ":" .. fallback
              end
              vim.schedule(function()
                vim.cmd("silent! doautoall nvim.lsp.enable FileType")
              end)
            end,
          })
        '';

        # Linux style uses literal tabs, eight columns wide. Other languages
        # retain the defaults above or their EditorConfig settings.
        luaConfigRC.c-indent = ''
          vim.api.nvim_create_autocmd("FileType", {
            pattern = { "c" },
            callback = function()
              vim.bo.expandtab = false
              vim.bo.tabstop = 8
              vim.bo.shiftwidth = 8
            end,
          })
        '';
        luaConfigRC.nix-indent = ''
          vim.api.nvim_create_autocmd("FileType", {
            pattern = { "nix" },
            callback = function()
              vim.bo.expandtab = true
              vim.bo.tabstop = 2
              vim.bo.shiftwidth = 2
            end,
          })
        '';
      };
    };
  };
}
