# This host's Nix store as a binary cache at https://cache.ts.t11s.net, for
# hosts that are away from the LAN. Hydra keeps the closures of master built
# here, so a client's `nh os switch` fetches them. Clients get the URL from
# t11s.caches. The DNS record is in the cloud-infra repo (terraform/juicy-j-cache.tf).
_:
let
  bind = "127.0.0.1:5000";
in
{
  services.harmonia.cache = {
    enable = true;
    # The key the Nix daemon here signs its own builds with (secret-key-files
    # in default.nix), so clients need no public key beyond juicy-j-1. Paths
    # that swaine built arrive signed swaine-1, which they also trust. The
    # file stays root-only: the unit receives it as a systemd credential.
    signKeyPaths = [ "/var/lib/nix-signing/juicy-j-1.sec" ];
    settings = {
      # Caddy (caddy.nix) is the only way in.
      inherit bind;
      # cache.nixos.org is 40 and lower wins, so clients ask it first and the
      # uplink here only serves what upstream does not have.
      priority = 50;
    };
  };

  services.caddy.virtualHosts."cache.ts.t11s.net".extraConfig = ''
    import internal_tls
    reverse_proxy ${bind}
  '';
}
