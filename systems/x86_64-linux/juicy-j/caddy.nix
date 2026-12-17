# The one Caddy on this host, terminating TLS for everything it serves over
# HTTPS. Only what the sites share lives here. Each service declares its own
# virtual host next to its config (hydra.nix, cache.nix) and gets a
# certificate from the internal CA with `import internal_tls`.
_: {
  services.caddy = {
    enable = true;
    globalConfig = ''
      acme_ca https://turing.lan/acme/acme/directory
    '';
    # turing validates over TLS-ALPN on 443; nothing here listens on 80.
    extraConfig = ''
      (internal_tls) {
        tls {
          issuer acme {
            disable_http_challenge
          }
        }
      }
    '';
  };

  networking.firewall.allowedTCPPorts = [ 443 ];
}
