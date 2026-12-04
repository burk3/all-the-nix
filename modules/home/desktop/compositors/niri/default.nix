{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  inherit (lib) mkEnableOption;
  cfg = config.t11s.desktop.compositor.niri;
  c = config.lib.stylix.colors.withHashtag;
in
{
  options.t11s.desktop.compositor.niri.enable = mkEnableOption "enable niri compositor config";
  config = lib.mkIf cfg.enable {
    # Match NixOS when validating standalone homes; background-effect needs unstable.
    programs.niri.package = lib.mkDefault pkgs.niri-unstable;

    # dpms used to be wired by hand here; noctalia screen_off drives niri IPC now
    home.packages = with pkgs; [
      brightnessctl
    ];
    programs.niri.settings = {
      xwayland-satellite = {
        enable = true;
        path = lib.getExe pkgs.xwayland-satellite-unstable;
      };
      input.keyboard.numlock = true;
      input.focus-follows-mouse.enable = true;
      input.touchpad = {
        enable = true;
        dwt = true;
        natural-scroll = true;
        click-method = "clickfinger";
        scroll-factor = 0.5;
        tap = false;
      };
      gestures.hot-corners.enable = false;
      layout = {
        preset-column-widths = [
          { proportion = 1.0 / 3.0; }
          { proportion = 1.0 / 2.0; }
          { proportion = 2.0 / 3.0; }
        ];
        default-column-width = {
          proportion = 1.0 / 3.0;
        };
        gaps = 16;
        center-focused-column = "never";
        focus-ring = {
          enable = true;
          width = 2;
          active.gradient = {
            from = c.base0A; # rose
            to = c.base08; # love
            angle = 45;
          };
          # niri's own grey and dark red otherwise
          inactive.color = c.base03;
          urgent.color = c.base08;
        };
        # where a dragged window will land; niri's light blue otherwise
        insert-hint.display.color = "${c.base0D}80";
        border = {
          enable = false;
          width = 2;
          active.color = c.base09; # gold
          inactive.color = c.base07; # highlight high
          urgent.color = c.base08; # love
        };
        shadow = {
          enable = true;
          softness = 10;
          spread = 4;
          offset.x = 3;
          offset.y = 3;
          color = "${c.base00}99"; # as in the hyprland module
        };
      };
      screenshot-path = "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png";
      window-rules = [
        ## not supported in the module yet. see end of file
        # {
        #   # from noctilia-shell docs
        #   # apps: blur them all without xray for a better look
        #   background-effect = {
        #     blur = true;
        #     xray = false;
        #   };
        # }
        {
          matches = [ { app-id = "firefox$"; } ];
          default-column-width = {
            proportion = 2.0 / 3.0;
          };
        }
        {
          matches = [
            {
              app-id = "firefox$";
              title = "^Picture-in-Picture$";
            }
          ];
          open-floating = true;
        }
        {
          matches = [ { app-id = "^org\\.wezfurlong\\.wezterm$"; } ];
          default-column-width = { };
        }
        {
          matches = [ { app-id = "^mpv$"; } ];
          open-floating = true;
        }
        {
          geometry-corner-radius = lib.genAttrs [ "top-left" "top-right" "bottom-left" "bottom-right" ] (
            _: 8.0
          );
          clip-to-geometry = true;
        }
        {
          matches = [
            {
              app-id = "^steam$";
              title = "^notificationtoasts";
            }
          ];
          open-floating = true;
        }
        # from noctalia docs: give its settings window a sane floating size
        {
          matches = [ { app-id = "^dev\\.noctalia\\.Noctalia$"; } ];
          open-floating = true;
          default-column-width.fixed = 1080;
          default-window-height.fixed = 920;
        }
      ];
      layer-rules = [
        {
          matches = [ { namespace = "^launcher$"; } ];
          baba-is-float = true;
        }
        {
          matches = [ { namespace = "^noctalia-backdrop"; } ];
          place-within-backdrop = true;
        }
        ## not supported in module yet. see end of file.
        # {
        #   # from noctalia docs
        #   # Noctalia: blur everywhere without xray for a better look
        #   matches = [ { namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd)$"; } ];
        #   background-effect = {
        #     xray = false;
        #   };
        # }
      ];
      # noctalia asks for this so its notifications and window activation work
      debug.honor-xdg-activation-with-invalid-serial = [ ];
      binds = import ./binds.nix { inherit config lib pkgs; };
      # No lid-close action: logind suspends on lid close (unless an external
      # monitor is attached), and niri turns the laptop panel off itself.
      # For the uwsm-managed session: export WAYLAND_DISPLAY/DISPLAY into the
      # systemd user manager and mark the compositor unit started, so
      # graphical-session.target is reached. Harmless (exits 0 with a warning)
      # when niri is launched outside uwsm via the plain niri.desktop session.
      spawn-at-startup = [
        {
          command = [
            "${pkgs.uwsm}/bin/uwsm"
            "finalize"
          ];
        }
      ];
    };
    ## dirty hack!
    # the following uses a niri flake internal api to write some configs that
    # are unsupported by the module as of now. i expect these will go away at
    # some point.
    xdg.configFile.niri-config.source =
      let
        inherit (inputs.niri.lib.internal) validated-config-for;
        inherit (config.programs.niri) finalConfig package;
      in
      lib.mkForce (
        validated-config-for pkgs package ''
          ${finalConfig}

          window-rule {
            background-effect {
              blur true
              xray false
            }
          }

          layer-rule {
            match namespace="^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd)$"
            background-effect {
              xray false
            }
          }
        ''
      );
  };
}
