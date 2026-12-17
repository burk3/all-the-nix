{
  pkgs,
  lib,
  inputs,
  ...
}:
let
  ethIF = "enp191s0";
  _wifiIF = "wlp192s0";
  sfpIF = "sfp0";
in
{
  imports = [
    # the A16 observability container and the a16 CLI
    inputs.glymur-flake.nixosModules.observer-host
    inputs.nixos-hardware.nixosModules.framework-desktop-amd-ai-max-300-series
    ./hardware-configuration.nix
    ./monitoring.nix
    ./caddy.nix
    ./hydra.nix
    ./cache.nix
    ./ai.nix
    ./rescue-terminal.nix
    ./samba.nix
  ];
  # The A16 (earl) lab: a16-obs owns the null-modem cable's host end,
  # receives heartbeats/netconsole, scrapes the A16's node_exporter.
  lab.a16Obs = {
    enable = true;
    users = [ "burke" ];
    openFirewall = true;
    lanInterfaces = [ "sfp0" ];
    # Heartbeats, netconsole and journal uploads over Tailscale, from these
    # nodes only: earl and lab-pi, the edge box when travelling
    # (snapx2ee-bringup bead dzjm).
    tailscaleSources = [
      "100.89.242.25" # earl
      "100.96.219.115" # lab-pi
    ];
    # The A16's host names for journal/log queries: earl, and zenbook-a16 for
    # the bring-up testbed system and older logs. Metrics keep
    # host="zenbook-a16" either way.
    a16Hostname = "earl,zenbook-a16";
    # The host end of the A16 null-modem cable.
    serial.usbSerial = "A601HIHT";
    # The A16's node_exporter: USB NIC, Wi-Fi (also the a16 CLI's A16_HOSTS).
    vmagent.targets = [
      {
        address = "10.1.1.165:9100";
        nic = "usb";
      }
      {
        address = "10.1.1.167:9100";
        nic = "wifi";
      }
      {
        address = "100.89.242.25:9100";
        nic = "tailscale";
      }
    ];
  };

  ### identity
  networking.hostName = "juicy-j";
  time.timeZone = "America/Los_Angeles";

  t11s.enable = true;
  t11s.caches.enable = true;
  t11s.systemType = "workstation";
  t11s.mainUser.name = "burke";
  t11s.mainUser.description = "Burke Cates";
  t11s.remotebuild.serveBuilds = true;
  t11s.remotebuild.hosts = [ "swaine" ];
  # Sign everything this daemon builds (Hydra's x86_64 builds included), so
  # other hosts can `nix copy` from here without --no-check-sigs. Made by hand
  # with `nix key generate-secret`; the public half is in modules/nixos/caches.
  nix.settings.secret-key-files = [ "/var/lib/nix-signing/juicy-j-1.sec" ];
  t11s.nixbuild-dot-net.enable = false; # swaine builds aarch64-linux now
  t11s.internalCA.enable = true;
  t11s.flakeUpdateBot = {
    enable = true;
    repo = "burk3/all-the-nix";
    hosts = [
      "juicy-j"
      "freddie-kane"
    ];
  };

  t11s.ups = {
    # will enable when I get the UPS
    enable = false;
    mode = "shutdown";
    shutdownAfterSeconds = 60;
    # this didn't work on this model. maybe others will be better?
    killpower = true;
  };

  # Not a gaming box: skip Steam (and with it the whole 32-bit/i686 userspace,
  # which is uncached and currently fails to build at i686 numpy).
  programs.steam.enable = false;

  stylix.targets.console.enable = true;

  ### Nix store upkeep
  # determinate-nixd already collects garbage on its own, but only under disk
  # pressure and only unrooted paths: it never expires old generations. These
  # timers do the scheduled part. User profiles (home-manager, `nix profile`)
  # are pruned by the matching nix.gc in homes/x86_64-linux/burke@juicy-j.
  nix.gc = {
    automatic = true;
    dates = "Sun 03:00";
    options = "--delete-older-than 30d";
  };
  nix.optimise = {
    automatic = true;
    dates = [ "Sun 05:00" ]; # after the GC, so it only hardlinks what survived
  };
  nix.settings = {
    auto-allocate-uids = true;
    extra-system-features = [ "uid-range" ];
    use-cgroups = true;
    experimental-features = [
      "auto-allocate-uids"
      "cgroups"
    ];
  };

  ### firmware/hardware/lowlevel
  boot = {
    lanzaboote = {
      enable = true;
      pkiBundle = "/var/lib/sbctl";
    };
    # loader.systemd-boot.enable = true;
    loader.systemd-boot.enable = lib.mkForce false;
    loader.efi.canTouchEfiVariables = true;
    initrd.systemd.tpm2.enable = true;

    # set max memory that can be used for GPU
    kernelParams = [
      "amdttm.pages_limit=27648000"
      "amdttm.page_pool_size=27648000"
    ];
  };

  ### Net
  networking.useDHCP = false;
  networking.interfaces.${ethIF}.wakeOnLan.enable = true;
  systemd.network = {
    enable = true;
    wait-online.enable = true;
    # satisfied as soon as ANY link is online — sfp0 primary, ether DHCP backup
    wait-online.anyInterface = true;
    networks."10-ether" = {
      matchConfig.Name = ethIF;
      networkConfig.DHCP = "yes";
      dhcpV4Config.UseDNS = true;
      dhcpV6Config.UseDNS = true;
    };
    networks."20-sfp" = {
      matchConfig.Name = sfpIF;
      networkConfig.DHCP = "yes";
      dhcpV4Config.UseDNS = true;
      dhcpV6Config.UseDNS = true;
    };
  };

  # The Aquantia/Marvell AQtion 10G NIC (atlantic driver) silently corrupts or
  # drops packets when the kernel hands it UDP segmentation offload work, which
  # is exactly what WireGuard/tailscale does (it sends via UDP_SEGMENT). Plain
  # UDP and TCP are unaffected, so this only shows up as ~13% loss on tailscale
  # traffic *sent* from this host, collapsing throughput to ~350 kB/s. That in
  # turn made remote builds served from here appear to hang: the build itself
  # was fast, but copying outputs back to the client crawled.
  # Measured over tailscale, juicy-j -> freddie-kane: 360 kB/s -> 60.8 MB/s.
  systemd.services.disable-sfp0-udp-gso = {
    description = "Disable broken UDP segmentation offload on ${sfpIF} (atlantic)";
    bindsTo = [ "sys-subsystem-net-devices-${sfpIF}.device" ];
    after = [ "sys-subsystem-net-devices-${sfpIF}.device" ];
    wantedBy = [ "sys-subsystem-net-devices-${sfpIF}.device" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.ethtool}/bin/ethtool -K ${sfpIF} tx-udp-segmentation off";
    };
  };

  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    allowPing = true;
    allowedTCPPorts = [
      22
      2022 # eternal-terminal (services.eternal-terminal); module does not open this itself
      8080
    ];
  };

  # Permanent iperf3 server (TCP 5201, opened on all interfaces like the
  # manual entry it replaces) for throughput tests from the LAN, e.g. earl's
  # USB NIC stress runs.
  services.iperf3 = {
    enable = true;
    openFirewall = true;
  };

  ### Hardware services
  services.hardware.bolt.enable = true;
  # Match the Aquantia (atlantic) NIC by driver rather than MAC: the adapter is
  # USB4/Thunderbolt-attached, so its PCIe bus address is enumerated at hotplug
  # and isn't stable, while the driver name is. sfp0 is the only atlantic NIC.
  #
  # Being behind a USB4 port, the NIC is marked untrusted, so its IOMMU group
  # defaults to strict mode: every RX page unmap in aq_ring_rx_fill blocks on an
  # IOTLB flush (iommu_completion_wait), pinning a core in softirq and capping
  # RX at ~2.3 Gbit/s. Switching the group to lazy flushing (DMA-FQ) keeps
  # translation on but batches invalidations. The kernel allows this live
  # switch even for untrusted devices, so do it as soon as the driver binds.
  # Measured vs lofty305: RX 2.3 -> 9.2 Gbit/s, bidir 6.2 -> ~15 Gbit/s.
  services.udev.extraRules = ''
    SUBSYSTEM=="net", ACTION=="add", DRIVERS=="atlantic", NAME="sfp0"
    SUBSYSTEM=="pci", ACTION=="bind", DRIVER=="atlantic", RUN+="${pkgs.runtimeShell} -c 'echo DMA-FQ > /sys%p/iommu_group/type'"
  '';

  ### Software
  services.sshd.enable = true;
  services.eternal-terminal.enable = true;
  environment.systemPackages = with pkgs; [ via ];

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "24.11"; # Did you read the comment?
}
