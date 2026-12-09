{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
# earl, Burke's ASUS Zenbook A16 (UX3607OA, Snapdragon X2 Elite Extreme /
# Glymur). No private inputs:
#
#   hardware   inputs.glymur-flake.nixosModules.default: kernel, firmware
#              (ASUS BSP), DTB/cmdline, speakers, fTPM, board quirks
#   lab        inputs.glymur-flake.nixosModules.lab: serial console,
#              heartbeat, boot counting, observability, a16-snap, bench
#   this file  identity, t11s knobs, disk layout, desktop choices, and the
#              lab's own values (observer address, serial number, access)
#
# Both modules come in through flake.nix (systems.hosts.earl.modules).
#
# This is the system for the btrfs reinstall (disko.nix, after 26.11). The A16 still runs the bring-up repo's
# ext4 system until then; the pre-switch check below refuses to install earl
# there. Deploy with `nixos-rebuild boot` + reboot, never `switch`, so boot
# counting can fall back from a bad generation.
{
  imports = [
    inputs.disko.nixosModules.disko
    ./disko.nix
  ];

  ### identity
  networking.hostName = "earl";
  time.timeZone = "America/Los_Angeles";

  t11s.enable = true;
  t11s.caches.enable = true;
  t11s.systemType = "laptop";
  t11s.mainUser.name = "burke";
  t11s.mainUser.description = "Burke Cates";
  t11s.internalCA.enable = true;
  # aarch64 builds go to swaine (the A16 resets under sustained build load).
  t11s.remotebuild.hosts = [ "swaine" ];

  ### hardware (glymur-flake). The kernel is built with glymur-flake's pinned
  ### nixpkgs, so bumping this repo's nixpkgs doesn't rebuild it, and it stays
  ### the derivation the bring-up tested.
  hardware.asus-zenbook-a16 = {
    kernel.pkgs = inputs.glymur-flake.lib.kernelPkgs;
    # The two optional lab patches (default off): on, so the kernel stays
    # the one the bring-up tested; turn off when no longer needed.
    kernel.labPatches.dpLinkTrainingFaultInjection.enable = true;
    kernel.labPatches.qmpComboDpPowerOnDiag.enable = true;
    # ccache in swaine's (and this host's) build sandbox for kernel builds.
    kernel.ccache.enable = true;
    audio.speakers.dsp.enable = true;
    irEmitter.stage = "first-light";
    # The emitter as a V4L2 flash sub-device linked from the HM1092
    # (flash-leds); ni-howdy drives its torch through it. Same currents
    # and 15 s cap as the sysfs path. The sub-device is root-only.
    irEmitter.v4l2Flash = true;
    # Face login is ni-howdy's (below). glymur-flake's howdy module (howdy
    # behind a16-ir-bridge on a v4l2loopback node, plus WirePlumber's wait
    # for the bridge) stays off, its default.
    # The firmware TPM (/dev/tpm0, /dev/tpmrm0; on by default, stated here
    # because LUKS/TPM plans depend on it). systemd's TPM2 units stay off
    # (the board default) until the driver has many boots behind it.
    tpm.enable = true;
    # cam/qcam and v4l-utils for the cameras' raw path.
    camera.tools.enable = true;
    # libcamera with auto exposure for the HM1092 IR camera (mono soft
    # ISP, sensor helper, tuning); the overlay below puts it in the closure.
    camera.irLibcamera.enable = true;
    # The Hexagon NPU model server (inference.*) stays off: the bring-up
    # system's catalog was three ~2.3 GB GGUFs fetched at build time; a
    # catalog would live here (bead snapx2ee-bringup-jka.17).
  };
  # Rebuild libcamera's dependents against the patched one, rather than
  # irLibcamera's system.replaceDependencies, which needs import-from-derivation
  # and so fails Hydra's evaluation. Swaine builds the rebuilt stack for Hydra.
  nixpkgs.overlays = [ inputs.glymur-flake.overlays.libcamera-a16 ];

  ### ni-howdy: IR face login on libcamera (bead snapx2ee-bringup-540.6).
  ### The daemon is D-Bus activated and shares the one CSID with the
  ### webcam: while an app streams the webcam, face login reports the
  ### camera busy and PAM falls through to the next module. Enrol with
  ### `ni-howdy add` (polkit asks for the password; over SSH on the
  ### terminal), check with `ni-howdy test`.
  services.ni-howdy = {
    enable = true;
    # Face only where it saves typing without granting root: "login".
    # Not sudo or polkit-1: any process running as burke can start an
    # elevation (sudo, or run0/pkexec with its own terminal polkit agent,
    # which shares polkit-1 with the noctalia dialog) while Burke happens
    # to look at the screen, and the face would approve it; a password or
    # fingerprint needs a deliberate act. Face then password: the face
    # gives up within 4 s. "login" covers three: the console,
    # greetd (whose auth is a substack of login; listing greetd too would
    # try the face twice) and noctalia's lock screen, which runs PAM only
    # on Enter (allow_empty_password in home burke@earl) and drives fprintd
    # itself. A face login at greetd leaves gnome-keyring locked:
    # pam_gnome_keyring only runs on the password path.
    pam.services = [ "login" ];
    # login asks first: "Password (Enter for face): ". tuigreet remembers
    # the user and greetd starts PAM as soon as the greeter shows, so an
    # instant face check logged in before a session (F3) could be picked.
    # Enter looks for the face; a typed password goes straight to pam_unix
    # and gnome-keyring (no camera, keyring unlocked). The lock screen
    # (noctalia-pam-helper answers this first prompt with what was typed)
    # no longer waits on the face when a password is typed.
    pam.promptFirst = [ "login" ];
    # "Looking for your face..." before the attempt, as howdy's
    # detection_notice did.
    pam.notice = true;
    # Built with this system's nixpkgs, so its libcamera is pkgs.libcamera,
    # which camera.irLibcamera swaps for the patched one (mono soft ISP,
    # HM1092 helper; ni-howdy's AE needs ExposureTime/AnalogueGain).
    package = pkgs.callPackage "${inputs.ni-howdy}/nix/package.nix" { };
    settings = {
      camera = {
        backend = "libcamera";
        # The HM1092 (libcamera's camera ID is its DT path).
        id = "/base/soc@0/cci@ac15000/i2c-bus@0/camera@24";
        size = "560x360";
      };
      # The emitter's V4L2 flash sub-device, found from the HM1092's
      # flash-leds link. Brightness 255 is clamped to the torch control's
      # maximum, which is the DT's approved led-max-microamp (100 mA for
      # first-light); 15 s on-time cap per session (also ni-howdy's ceiling).
      emitter = {
        kind = "v4l2-flash";
        flash = "auto";
        sensor = "hm1092";
        brightness = 255;
        max_on_s = 15;
      };
    };
  };

  ### lab (glymur-flake's lab module, this lab's values)
  # juicy-j as the observer, the A16-end FTDI.
  lab.network.observer.address = "10.1.1.20";
  lab.zenbook.serialConsole.serial = "A106VJGP";
  lab.zenbook.ccacheHost.enable = true;
  lab.zenbook = {
    observability.enable = true;
    snap.enable = true;
    bench.enable = true;
  };
  # Lab access for agents (root over SSH; t11s.internalCA trusts the
  # step-CA user certs), and root shells on the serial line.
  services.openssh.enable = true;
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINB1Sw6DgkSfZhsFcNig7dY3IcFbyCYCvIp4gvr9gDeY burke@juicy-j"
  ];
  boot.initrd.systemd.emergencyAccess = true;
  systemd.services.emergency.environment.SYSTEMD_SULOGIN_FORCE = "1";
  systemd.services.rescue.environment.SYSTEMD_SULOGIN_FORCE = "1";

  ### boot: systemd-boot with boot counting (the lab module), boot + reboot
  # No USB autosuspend while SSH depends on a USB NIC.
  boot.kernelParams = [ "usbcore.autosuspend=-1" ];
  boot.loader.systemd-boot.enable = true;
  # 10 generations fit the 2 GiB ESP (~100 MB each).
  boot.loader.systemd-boot.configurationLimit = 10;
  # The firmware ignores BootOrder writes; systemd-boot is reached through
  # \EFI\BOOT\BOOTAA64.EFI.
  boot.loader.efi.canTouchEfiVariables = false;
  networking.networkmanager.enable = true;
  # DHCP leases visible in the journal (USB NIC stress tests): DHCP4/DHCP6
  # at INFO, everything else at the module's default WARN. A domains list
  # without DEFAULT would log only the domains it names.
  networking.networkmanager.settings.logging.domains = "DEFAULT,DHCP4:INFO,DHCP6:INFO";
  # The USB NIC (enu1) and Wi-Fi share 10.1.1.0/24. Answer ARP for an
  # address only on the interface that holds it, and source ARP requests
  # from the outgoing interface's own address, so neither MAC answers for
  # the other's IP (ARP flux) and LAN peers keep the right MAC per address.
  boot.kernel.sysctl = {
    "net.ipv4.conf.all.arp_ignore" = 1;
    "net.ipv4.conf.default.arp_ignore" = 1;
    "net.ipv4.conf.all.arp_announce" = 2;
    "net.ipv4.conf.default.arp_announce" = 2;
  };

  # Refuse to install earl onto the A16's current ext4 system (the bring-up
  # repo's zenbook-a16): its fileSystems are disko.nix's btrfs subvolumes,
  # which don't exist there, so the new default entry would not mount root.
  # Runs before the bootloader is touched, for switch/boot/test alike.
  # Override (only if you know the layout matches): NIXOS_NO_CHECK=1.
  system.preSwitchChecks.earl-btrfs-root = ''
    fstype=$(${pkgs.util-linux}/bin/findmnt -n -o FSTYPE --target / || true)
    if [ "$fstype" = ext4 ]; then
      echo "earl expects the btrfs layout of systems/aarch64-linux/earl/disko.nix;" >&2
      echo "/ here is ext4 (the bring-up repo's zenbook-a16). Not installing $1 ($2)." >&2
      exit 1
    fi
  '';

  ### installer: `nix build .#nixosConfigurations.earl.config.system.build.for-real-installer-iso`,
  ### dd to a USB stick, boot it from the Esc menu, `sudo install-for-real`.
  t11s.forRealInstaller = {
    enable = true;
    # The firmware gives no usable devicetree: systemd-boot loads the
    # live system's DTB (the board's, with its overlays) before the kernel.
    efiBootloader = "systemd-boot";
    liveModules = [
      inputs.glymur-flake.nixosModules.default
      {
        # earl's kernel settings (pinned package set, lab patches, the lab
        # module's Kconfig, ccache), so the live system boots the same
        # kernel derivation: one build, the kernel the bring-up tested.
        hardware.asus-zenbook-a16.kernel = {
          inherit (config.hardware.asus-zenbook-a16.kernel)
            pkgs
            variant
            config
            labPatches
            extraPatches
            ccache
            ;
        };
        # ... and the same DTB overlays (the board's plus this one).
        hardware.asus-zenbook-a16.irEmitter.stage = config.hardware.asus-zenbook-a16.irEmitter.stage;
        # The board's curated initrd list and firmware subset, not the
        # installer's generic PC modules and all of linux-firmware. The DSPs
        # still start in the initrd (firmware.dsp.mode = "initrd", as on
        # earl and the microSD rescue), before the ISO's USB stick is used;
        # `lab.a16.dsp=off` at the systemd-boot editor skips them.
        hardware.enableAllHardware = lib.mkForce false;
        # Nothing to play or seal in an installer.
        hardware.asus-zenbook-a16.audio.enable = false;
        hardware.asus-zenbook-a16.tpm.enable = false;
        boot.kernelParams = [
          # The ISO is on USB: no autosuspend (dwc3/PHY suspend bugs).
          "usbcore.autosuspend=-1"
          # Kernel messages also on the lab's FTDI serial line (a16-obs
          # records it); the last console, the screen, gets the shell.
          "console=ttyUSB0,115200"
          "console=tty0"
        ];
      }
    ];
    # Only the internal NVMe: never the microSD reader or the USB stick.
    preInstallChecks = map (disk: ''
      tran=$(lsblk -dno TRAN ${disk})
      if [[ $tran != nvme ]]; then
        echo "${disk} is on '$tran', not the internal NVMe:" >&2
        lsblk -o NAME,SIZE,TRAN,MODEL,SERIAL >&2
        exit 1
      fi
      echo "    ${disk}: $(lsblk -dno MODEL,SERIAL,SIZE ${disk})"
    '') (lib.mapAttrsToList (_: d: d.device) config.disko.devices.disk);
  };

  ### desktop services the bring-up system had through Plasma (gen 119):
  ### battery state for noctalia, power profiles, removable media.
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  services.udisks2.enable = true;

  ### base-module overrides for this machine
  # Native arm64 Steam (the steam-aarch64 input, flake.nix) on the 4 KiB-page
  # kernel; it provides `steam` itself and asserts that nixpkgs' x86
  # programs.steam (on by default in the base module) is off. Unfree: the
  # base module's allowUnfree covers it.
  programs.steam.enable = false;
  programs.steam-aarch64.enable = true;
  hardware.steam-hardware.enable = true;
  # The arm64 client uses host libraries, gtk2 among them, which this nixpkgs
  # marks broken ahead of its removal (before 27.05, NixOS/nixpkgs#410814).
  # Allowed for gtk2 only, as a warning, until steam-aarch64 drops it.
  nixpkgs.config.problems.handlers."gtk+".broken = "warn";

  ### suspend: s2idle only (mem_sleep_default comes from the hardware module)
  systemd.sleep.settings.Sleep = {
    AllowHibernation = "no";
    AllowHybridSleep = "no";
    AllowSuspendThenHibernate = "no";
  };
  services.logind.settings.Login.HandlePowerKey = "suspend";
  boot.extraModprobeConfig = ''
    options cfg80211 ieee80211_regdom=US
  '';

  environment.systemPackages = with pkgs; [
    dtc
    pciutils
    stress-ng
    usbutils
    nvme-cli
    smartmontools
    tpm2-tools
    # GPU checks and benchmarks, as on the bring-up system (glmark2 and
    # vkmark also come with a16-bench).
    glmark2
    vkmark
    mesa-demos # eglinfo, glxinfo
    vulkan-tools # vulkaninfo, vkcube
    libdrm # modetest
    # FurMark with its arm64 unpack fixed. Unfree: glymur-flake builds it
    # with an allowance for furmark alone.
    inputs.glymur-flake.packages.${pkgs.stdenv.hostPlatform.system}.furmark
  ];

  # A fresh install (the btrfs reinstall), on 26.11.
  system.stateVersion = "26.11";
}
