{ config, lib, ... }:
let
  cfg = config.t11s.caches;
  inherit (config.t11s) systemType;
  hasScreen = (systemType == "workstation") || (systemType == "laptop");
in
with lib;
{
  options.t11s.caches = {
    enable = mkEnableOption "enable some standard set of caches for stuff in this flake";
  };
  config = mkIf cfg.enable {
    nix.settings.substituters = [
      "https://nix-community.cachix.org"
      "https://cache.numtide.com"
      # burk3's own flakes (nix-exporter), pushed from their GitHub Actions
      "https://burk3.cachix.org"
    ]
    # juicy-j's store, served by harmonia on the tailnet. Hydra keeps the
    # closures of master built there (systems/x86_64-linux/juicy-j/cache.nix).
    # Not on the host that serves it: it would only be asking itself, and its
    # builds, Hydra's included, would then depend on the cache answering.
    ++ optional (!config.services.harmonia.cache.enable) "https://cache.ts.t11s.net"
    # noctalia is the desktop shell, so only hosts with a screen build it
    ++ optional hasScreen "https://noctalia.cachix.org";

    nix.settings.trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "burk3.cachix.org-1:lrEh0jbE0525QZA8hcH/Sx2EuZT6mWzm5qyV5PO6nbc="
      # the builders' own stores (secret-key-files on each); cache.ts.t11s.net
      # serves paths signed with either
      "juicy-j-1:mi+kZ9l4ujtfSUvuC76CwgItufbGEp0jaRHBrmPQ5bA="
      "swaine-1:yp2sR64qfE+8NhT/DZnzVSY/nF2Eug7ANKNuecQcfIs="
    ]
    ++ optional hasScreen "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4=";

    # cache.ts.t11s.net only answers on the tailnet, so it is often out of
    # reach, and Nix remembers a cache for a week after last seeing it. Without
    # fallback, an error from the last substituter asked (this one: its
    # priority of 50 sorts it after the rest) fails the build instead of
    # building locally. With it, Nix drops the cache for a minute and carries
    # on. The price: a failed download from any cache now means building from
    # source, not an error.
    nix.settings.fallback = true;
    # Seconds per attempt for an HTTP cache to accept a connection (default
    # 15). Nix tries five times, so a cache that drops packets costs about 25
    # seconds per Nix process; a name that does not resolve costs about one.
    # Remote builders over ssh have their own timeout (remotebuilder module).
    nix.settings.connect-timeout = 5;
  };
}
