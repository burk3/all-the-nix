# juicy-j binary cache over HTTPS

## Intent

earl is going travelling. Today it cannot substitute from juicy-j at all: its
only home substituter is swaine over `ssh-ng`. juicy-j's store already holds
every host's closure (Hydra keeps `master` built, including `nixos.earl`), so
serving that store over HTTPS on the tailnet lets `nh os switch` on earl fetch
instead of build, from anywhere.

## Goals

- `https://cache.ts.t11s.net` serves juicy-j's store as a Nix binary cache,
  reachable from the tailnet, with a cert from the internal CA.
- Every host with `t11s.caches.enable` uses it, with no extra setup on the host.
- A host that cannot reach juicy-j (off the tailnet) is not slowed down
  noticeably.

## Non-goals

- Changing or removing the `ssh-ng` substituters in `t11s.remotebuild`.
- Exposing the cache outside the tailnet/LAN.
- A `cache.lan` name. LAN hosts reach the tailnet name fine, and it would need
  a router DNS record.
- A separate cache store (attic, S3). Hydra's store is the cache.

## Approaches

1. **harmonia behind the existing Caddy** (picked). One NixOS service, serves
   the live store, signs on the fly, streams NARs with zstd and range support.
   Caddy and its ACME setup are already there for Hydra.
2. **nix-serve / nix-serve-ng.** Same shape, slower, and nothing it does that
   harmonia does not.
3. **attic or an S3 bucket.** A second copy of the store that something has
   to push into and garbage-collect. Worth it for a cache that outlives the
   machine; not for this.

## Design

### juicy-j (`systems/x86_64-linux/juicy-j/cache.nix`, imported from `default.nix`)

- `services.harmonia.cache.enable = true`, bound to `127.0.0.1` on a free
  port (5000 unless taken).
- `signKeyPaths = [ "/var/lib/nix-signing/juicy-j-1.sec" ]`, the key the Nix
  daemon already signs with. Clients already trust `juicy-j-1` and `swaine-1`
  (`modules/nixos/caches`), so no new public key is distributed. Paths that
  came from swaine carry `swaine-1` signatures already.
- `priority = 50`: cache.nixos.org (40) is asked first, so the home uplink
  only serves what upstream does not have.
- A Caddy virtual host `cache.ts.t11s.net`: `import internal_tls` and a
  `reverse_proxy` to harmonia.

### Caddy (`systems/x86_64-linux/juicy-j/caddy.nix`, imported from `default.nix`)

Moved out of `hydra.nix`, behaviour unchanged: `services.caddy.enable`, the
`acme_ca` for turing, and port 443 in the firewall. The repeated
`tls { issuer acme { disable_http_challenge } }` block becomes a Caddy snippet,
`(internal_tls)`, that each virtual host imports. `hydra.nix` keeps only its
own virtual host (`hydra.ts.t11s.net, hydra.lan`), and `cache.nix` declares
the cache's. A file, not a `t11s` module: juicy-j is the only host running
Caddy. Lift it into a module when a second one does.

### Clients (`modules/nixos/caches`)

- Add `https://cache.ts.t11s.net` to `nix.settings.substituters`.
- Set `nix.settings.fallback = true`. Found in review: the cache sorts last
  (priority 50), an error from the last substituter fails the build unless
  `fallback` is on, and Nix remembers a cache for 7 days after last reaching
  it. Without this, a host away from the tailnet could not build anything
  that is not in an upstream cache.
- Set `nix.settings.connect-timeout = 5`. It is per attempt and Nix makes five,
  so a cache that drops packets costs about 25 seconds per Nix process, after
  which it is disabled for 60. A name that does not resolve costs about 1.
- The host that runs harmonia does not list the cache (the module tests
  `services.harmonia.cache.enable`, not the hostname), so juicy-j's own
  builds, Hydra's included, never depend on the cache answering.

### DNS (`~/src/cloud-infra/terraform/juicy-j-cache.tf`)

- `aws_route53_record` A and AAAA for `cache.${var.ts_dns_zone}`, copied from
  `hydra.tf`, pointing at `local.juicy_j_tailnet_v4` / `_v6`.
- burke runs `terraform apply`.

### Docs

- A paragraph in `systems/x86_64-linux/juicy-j/CLAUDE.md`.

## Rollout order

1. Terraform record applied. Caddy cannot get a cert before turing can
   resolve the name and connect back to it for the TLS-ALPN challenge.
2. juicy-j switched; check `curl https://cache.ts.t11s.net/nix-cache-info`.
3. earl switched while still at home; check
   `nix path-info --store https://cache.ts.t11s.net <earl toplevel>`.

## Left to the builder

- harmonia's port, and exact option names for the nixpkgs in use (the module
  has both `services.harmonia.*` and `services.harmonia.cache.*`).
- Whether harmonia's worker count or zstd level need tuning.
