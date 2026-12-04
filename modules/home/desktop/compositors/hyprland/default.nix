# vim: foldmethod=marker
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.t11s.desktop.compositor.hyprland;
  hyprctl = "${pkgs.hyprland}/bin/hyprctl";
  jq = "${pkgs.jq}/bin/jq";
  # called when lid is closed
  lidSwitchOnScript = pkgs.writers.writeBash "lid-switch-on" ''
    log() {
      echo $(date --rfc-3339=seconds) lid-switch-on: "$@" >> /tmp/lid.log
    }
    # if this is running while the suspend target is still active, do nothing
    if systemctl is-active suspend ; then
      log suspend target active, exiting
      exit 0
    fi
    # if there is only one monitor, suspend the system
    # if there's more, just disable the internal monitor
    monitors_json=$(${hyprctl} -j monitors all)
    num_exts=$(${jq} 'map(select(.name != "eDP-1")) | length' <<< "$monitors_json")
    internal_enabled=$(${jq} -r '.[] | select(.name == "eDP-1") | .disabled==false' <<< "$monitors_json")
    log "$internal_enabled-$num_exts"
    case "$internal_enabled-$num_exts" in
      false-*)
        log 'false-*'
        log no internal monitor detected, assuming this is a delayed event and ignoring
        ;;
      true-0)
        log true-0
        systemctl suspend-then-hibernate
        ;;
      true-[1-9]*)
        log 'true-[1-9]*'
        log external monitors detected, disabling internal monitor
        ${hyprctl} eval 'hl.monitor({ output = "eDP-1", disabled = true })'
        ;;
      *)
        log 'fallback'
        ;;
    esac
  '';
  # called when lid is opened
  lidSwitchOffScript = pkgs.writers.writeBash "lid-switch-off" ''
    # if the internal monitor is disabled, enable it
    log() {
      echo $(date --rfc-3339=seconds) lid-switch-off: "$@" >> /tmp/lid.log
    }
    internal_disabled=$(${hyprctl} -j monitors all | ${jq} -r '.[] | select(.name == "eDP-1") | .disabled')
    log internal_disabled=$internal_disabled
    if [[ $internal_disabled != "false" ]]; then
      log enabling internal monitor
      ${hyprctl} eval 'hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = "auto" })'
    fi
  '';
  # UNWIRED: was hypridle's after_sleep_cmd; noctalia has no resume hook.
  afterSleepScript = pkgs.writers.writeBash "after-sleep" ''
    # handles waking up from sleep for various lid/monitor states
    # lid open,   intMon off, any number of extMons -> enable intMon
    # lid open,   intMon on,  any number of extMons -> do nothing
    # lid closed, intMon off, extMons == 0 -> enable intMon, suspend
    # lid closed, intMon on,  extMons == 0 -> suspend
    # lid closed, intMon off, extMons >= 1 -> noop
    # lid closed, intMon on,  extMons >= 1 -> disable intMon
    # FALLBACK -> turn on the internal monitor and dpms on

    lid_state=$(</proc/acpi/button/lid/LID0/state)
    lid=''${lid_state##* }
    monitors_json=$(${hyprctl} -j monitors all)
    internal_enabled=$(${jq} -r '.[] | select(.name == "eDP-1") | .disabled==false' <<< "$monitors_json")
    num_monitors=$(${jq} length <<< "$monitors_json")

    log() {
      echo $(date --rfc-3339=seconds) after-sleep: "$@" >> /tmp/lid.log
    }
    _enable_int() {
      log enable eDP-1
      ${hyprctl} eval 'hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = "auto" })'
    }
    _disable_int() {
      log disable eDP-1
      ${hyprctl} eval 'hl.monitor({ output = "eDP-1", disabled = true })'
    }
    _dpms_on() {
      log dpms on
      ${hyprctl} dispatch 'hl.dsp.dpms({ action = "on" })'
    }
    _suspend() {
      log systemctl suspend-then-hibernate
      systemctl suspend-then-hibernate
    }

    log "$lid-$internal_enabled-$num_monitors"
    case "$lid-$internal_enabled-$num_monitors" in
      open-false-[1-9]*)
        log 'open-false-[1-9]*'
        _enable_int
        _dpms_on
        ;;
      open-true-[1-9]*)
        log 'open-true-[1-9]*'
        _dpms_on
        ;;
      closed-false-1)
        log 'closed-false-1'
        _enable_int
        _suspend
        ;;
      closed-true-1)
        log 'closed-true-1'
        _suspend
        ;;
      closed-false-[1-9]*)
        log 'closed-false-[1-9]*'
        ;;
      closed-true-[1-9]*)
        log 'closed-true-[1-9]*'
        _disable_int
        ;;
      *)
        log 'fallback'
        _enable_int
        _dpms_on
        ;;
    esac
  '';
in
with lib;
{
  options.t11s.desktop.compositor.hyprland.enable = mkEnableOption "enable hyprland config";
  config = mkIf cfg.enable {
    home.packages = with pkgs; [
      brightnessctl
      # hy3's tab bars render with this; nothing else here needs a nerd font
      nerd-fonts.ubuntu
    ];

    programs.fuzzel.enable = true;

    # {{{ hyprland
    wayland.windowManager.hyprland =
      let
        terminal = "ghostty";
        fileManager = "nautilus";
        menu = config.t11s.desktop._launcherCmd;
        lock = "loginctl lock-session";
        # via noctalia IPC rather than wpctl/brightnessctl directly, for the OSD
        noctaliaMsg = "${lib.getExe config.programs.noctalia.package} msg";
        c = config.lib.stylix.colors;

        toLua = lib.generators.toLua { };
        # hl.bind(keys, dispatcher[, opts]); the dispatcher is a Lua expression
        bind = keys: dispatcher: opts: {
          _args = [
            keys
            (lib.generators.mkLuaInline dispatcher)
          ]
          ++ lib.optional (opts != { }) opts;
        };
        renderCall = name: value: "hl.${name}(${lib.concatMapStringsSep ", " toLua value._args})";
        exec = cmd: "hl.dsp.exec_cmd(${toLua cmd})";
        mainMod = "SUPER";
        # SUPER + <mods> + <key>
        mod = mods: key: lib.concatStringsSep " + " ([ mainMod ] ++ mods ++ [ key ]);
        # hy3's direction names, keyed by the vi keys bound to them
        vi = {
          H = "l";
          L = "r";
          K = "u";
          J = "d";
        };
        viBinds = mods: f: lib.mapAttrsToList (key: dir: bind (mod mods key) (f dir) { }) vi;
        # 1..10 on keys 1..9, 0
        tenBinds =
          mods: f: lib.genList (i: bind (mod mods (toString (lib.mod (i + 1) 10))) (f (i + 1)) { }) 10;

        hy3Config = {
          general.layout = "hy3";
          plugin.hy3 = {
            node_collapse_policy = 0;
            autotile = {
              enable = true;
              trigger_width = 800;
              trigger_height = 500;
            };
            tabs = {
              text_font = "Ubuntu Nerd Font";
              colors = {
                focused = "rgba(${c.base0C}ee)"; # foam
                urgent = "rgba(${c.base08}ee)"; # love
              };
            };
          };
        };
        hy3Binds = [
          (bind (mod [ "SHIFT" ] "C") "hy3.kill_active()" { })
          # and toggle focus for floats w/ mod+tab
          (bind (mod [ ] "Tab") "hy3.toggle_focus_layer({ warp = false })" { })
          (bind (mod [ "SHIFT" ] "T") ''hy3.make_group("tab")'' { })
          (bind (mod [ "SHIFT" ] "E") ''hy3.make_group("v")'' { })
          (bind (mod [ "SHIFT" ] "W") ''hy3.make_group("h")'' { })
          (bind (mod [ ] "A") ''hy3.change_focus("raise")'' { })
          (bind (mod [ "SHIFT" ] "A") ''hy3.change_focus("lower")'' { })
          (bind (mod [ ] "D") ''hy3.expand("expand")'' { })
          (bind (mod [ "SHIFT" ] "D") ''hy3.expand("base")'' { })
          (bind (mod [ "SHIFT" ] "X") ''hy3.change_group("opposite")'' { })
          (bind (mod [ "SHIFT" ] "backslash") ''hy3.move_to_workspace("special:magic")'' { })
        ]
        # Move focus with mainMod + vi move keys
        ++ viBinds [ ] (d: ''hy3.move_focus("${d}")'')
        ++ viBinds [ "CONTROL" ] (d: ''hy3.move_focus("${d}", { visible = true, warp = false })'')
        ++ viBinds [ "SHIFT" ] (d: ''hy3.move_window("${d}", { once = true })'')
        ++ viBinds [ "CONTROL" "SHIFT" ] (d: ''hy3.move_window("${d}", { once = true, visible = true })'')
        ++ tenBinds [ "CONTROL" ] (i: "hy3.focus_tab({ index = ${toString i} })")
        # Move active window to a workspace with mainMod + SHIFT + [0-9]
        ++ tenBinds [ "SHIFT" ] (i: ''hy3.move_to_workspace("${toString i}")'');
      in
      {
        enable = true;
        # Hyprland 0.57 reads only hyprland.lua.
        configType = "lua";
        # uwsm owns the session targets; this would fight it with an exec-once
        # that restarts hyprland-session.target. Only the uwsm session works now.
        systemd.enable = false;
        # null so HM leaves xdg.portal alone: it would point
        # NIX_XDG_DESKTOP_PORTAL_DIR at the home profile, hiding the system's
        # gtk/gnome backends from every session. The NixOS module installs this.
        portalPackage = null;
        # hyprexpo is gone from nixpkgs; it was gesture-only here anyway.
        # hyprspace/hycov are the packaged overview alternatives.
        plugins = with pkgs.hyprlandPlugins; [
          hy3
        ];
        # Each attribute renders as hl.<name>(...); a list renders one call per item.
        settings = {
          # {{{ hyprland.settings
          # (dropped exec-once nm-applet; noctalia has a network widget)
          monitor = {
            output = "";
            mode = "preferred";
            position = "auto";
            scale = "auto";
          };
          env = map (args: { _args = args; }) [
            [
              "XCURSOR_SIZE"
              "32"
            ]
            [
              "HYPRCURSOR_SIZE"
              "32"
            ]
            [
              "HYPRCURSOR_THEME"
              "Posy_Cursor_Black"
            ]
          ];
          config = {
            ecosystem.no_update_news = true;
            general = {
              gaps_in = 5;
              gaps_out = {
                top = 11;
                right = 15;
                bottom = 15;
                left = 15;
              };
              border_size = 2;
              # Rosé Pine Moon, matching niri.
              col = {
                active_border = {
                  colors = [
                    "rgba(${c.base0A}ee)" # rose
                    "rgba(${c.base08}ee)" # love
                  ];
                  angle = 45;
                };
                inactive_border = "rgba(${c.base07}aa)"; # highlight high
              };
              resize_on_border = false;
              allow_tearing = false;
              # hy3 (below) switches this once the plugin is in
              layout = "dwindle";
            };
            decoration = {
              rounding = 5;
              active_opacity = 1.0;
              inactive_opacity = 1.0;
              shadow = {
                enabled = true;
                range = 4;
                render_power = 3;
                color = "rgba(${c.base00}99)"; # stylix's own hyprland target uses this
              };
              blur = {
                enabled = true;
                size = 3;
                passes = 1;
                vibrancy = 0.1696;
              };
            };
            # inert under layout = hy3; kept for switching back. pseudotile was
            # dropped upstream with no replacement.
            dwindle = {
              preserve_split = true;
            };
            master = {
              new_status = "master";
            };
            misc = {
              force_default_wallpaper = 0;
              disable_hyprland_logo = true;
            };
            input = {
              numlock_by_default = true;
              kb_layout = "us";
              follow_mouse = 1;
              sensitivity = 0;
              touchpad = {
                natural_scroll = true;
                tap_to_click = false; # thank god
                tap_and_drag = false;
                clickfinger_behavior = true; # click with 2/3 fingers for right/middle
                scroll_factor = 0.5; # sloooow down
              };
            };
          };
          # 3-finger horizontal was the old default. bless up, fam
          gesture = {
            fingers = 3;
            direction = "horizontal";
            action = "workspace";
          };
          window_rule = [
            {
              # Ignore maximize requests from apps. You'll probably like this.
              name = "suppress-maximize-events";
              match.class = ".*";
              suppress_event = "maximize";
            }
            {
              # Fix some dragging issues with XWayland
              name = "fix-xwayland-drags";
              match = {
                class = "^$";
                title = "^$";
                xwayland = true;
                float = true;
                fullscreen = false;
                pin = false;
              };
              no_focus = true;
            }
            {
              # mpv should just float i guess
              name = "float-mpv";
              match.class = "mpv";
              float = true;
            }
            {
              name = "float-mame";
              match.class = "mame";
              float = true;
            }
          ];
          bind = [
            (bind (mod [ ] "Return") (exec terminal) { })
            (bind (mod [ "CONTROL" ] "Q") "hl.dsp.exit()" { })
            (bind (mod [ ] "E") (exec fileManager) { })
            (bind (mod [ ] "V") ''hl.dsp.window.float({ action = "toggle" })'' { })
            (bind (mod [ ] "R") (exec menu) { })
            (bind (mod [ ] "P") "hl.dsp.window.pseudo()" { }) # dwindle
            # inert under hy3
            (bind (mod [ ] "S") ''hl.dsp.layout("togglesplit")'' { })
            (bind (mod [ "SHIFT" ] "Z") (exec lock) { })
            (bind (mod [ ] "F") "hl.dsp.window.fullscreen()" { })
            (bind (mod [ "SHIFT" ] "F") ''hl.dsp.window.float({ action = "toggle" })'' { })
            (bind (mod [ "SHIFT" ] "S") (exec "${noctaliaMsg} screenshot-region") { })
            # noctalia has no per-window capture, so hyprshot stays for this one
            (bind (mod [ "CONTROL" ] "S") (exec "${lib.getExe pkgs.hyprshot} -m window") { })
            (bind (mod [ "ALT" ] "S") (exec "${noctaliaMsg} screenshot-fullscreen") { })
            # Example special workspace (scratchpad)
            (bind (mod [ ] "backslash") ''hl.dsp.workspace.toggle_special("magic")'' { })
            # Scroll through existing workspaces with mainMod + scroll
            (bind (mod [ ] "mouse_down") ''hl.dsp.focus({ workspace = "e+1" })'' { })
            (bind (mod [ ] "mouse_up") ''hl.dsp.focus({ workspace = "e-1" })'' { })
            # Move/resize windows with mainMod + LMB/RMB and dragging
            (bind (mod [ ] "mouse:272") "hl.dsp.window.drag()" { mouse = true; })
            (bind (mod [ ] "mouse:273") "hl.dsp.window.resize()" { mouse = true; })
          ]
          # Switch workspaces with mainMod + [0-9]
          ++ tenBinds [ ] (i: "hl.dsp.focus({ workspace = ${toString i} })")
          # Laptop multimedia keys for volume and LCD brightness
          ++
            map
              (
                k:
                bind k.key (exec "${noctaliaMsg} ${k.cmd}") {
                  locked = true;
                  repeating = true;
                }
              )
              [
                {
                  key = "XF86AudioRaiseVolume";
                  cmd = "volume-up";
                }
                {
                  key = "XF86AudioLowerVolume";
                  cmd = "volume-down";
                }
                {
                  key = "XF86AudioMute";
                  cmd = "volume-mute";
                }
                {
                  key = "XF86AudioMicMute";
                  cmd = "mic-mute";
                }
                {
                  key = "XF86MonBrightnessUp";
                  cmd = "brightness-up";
                }
                {
                  key = "XF86MonBrightnessDown";
                  cmd = "brightness-down";
                }
              ]
          ++ [
            (bind "XF86AudioNext" (exec "${noctaliaMsg} media next") { locked = true; })
            (bind "XF86AudioPause" (exec "${noctaliaMsg} media toggle") { locked = true; })
            (bind "XF86AudioPlay" (exec "${noctaliaMsg} media toggle") { locked = true; })
            (bind "XF86AudioPrev" (exec "${noctaliaMsg} media previous") { locked = true; })
            # go to sleep when shut, unless an external monitor is attached
            (bind "switch:on:Lid Switch" (exec "${lidSwitchOnScript}") { locked = true; })
            (bind "switch:off:Lid Switch" (exec "${lidSwitchOffScript}") { locked = true; })
          ];
          # }}} hyprland.settings
        };
        # hl.plugin.load only queues hy3: it loads after this file has run once,
        # then Hyprland runs the file again. The first run skips this block.
        extraConfig = ''
          local hy3 = hl.plugin.hy3
          if hy3 then
            hl.config(${toLua hy3Config})
            ${lib.concatMapStringsSep "\n  " (renderCall "bind") hy3Binds}
          end
        '';
      };
    # }}} hyprland
  };
}
