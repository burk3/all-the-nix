# juicy-j Binary Cache Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Serve juicy-j's Nix store at `https://cache.ts.t11s.net` and make every `t11s.caches` host substitute from it.

**Architecture:** harmonia on juicy-j listens on localhost; the existing Caddy (moved into its own file) terminates TLS with a cert from turing's ACME and proxies to it. Clients get the URL through `modules/nixos/caches`. The DNS record lives in the separate `~/src/cloud-infra` terraform repo.

**Tech Stack:** NixOS (`services.harmonia.cache`, `services.caddy`), Terraform (`aws_route53_record`).

**Spec:** `docs/superpowers/specs/2026-12-15-juicy-j-binary-cache-design.md`

## Global Constraints

- Work on a branch `juicy-j-cache` off `master`. New files must be `git add`-ed before any `nix eval` sees them (`lazy-trees`).
- Verification is `nix eval` of config values only. Do not run `nixos-rebuild`, `nh os switch/test/boot`, `terraform apply`, or restart any service: burke runs those (Task 5).
- Do not build full system closures to verify; burke drives those.
- Cache name: `cache.ts.t11s.net`. No `cache.lan`.
- harmonia bind: `127.0.0.1:5000`. Priority: `50`. Signing key: `/var/lib/nix-signing/juicy-j-1.sec`.
- No new entries in `trusted-public-keys`: `juicy-j-1` and `swaine-1` are already there.
- `t11s.remotebuild` and its `ssh-ng` substituters are not touched.
- Run `nix fmt` before each commit. Pipe-operator syntax elsewhere in the repo is intentional.

## Review Focus

- **Host off the tailnet:** a build on earl with juicy-j unreachable should lose at most about 25 seconds (five attempts of 5), then carry on and build locally. Pinned by `fallback = true` and `connect-timeout = 5` (Task 3, both added or corrected after the final review) and checked by hand in Task 5.
- **Signing key is root-only:** harmonia does not run as root. The module passes `signKeyPaths` through systemd `LoadCredential`, so the key's mode must not be loosened. Task 2 checks the unit uses `LoadCredential`.
- **Hydra's vhost after the move:** `hydra.ts.t11s.net, hydra.lan` must keep the same name string and issuer so Caddy reuses its certs. Task 1 compares the rendered Caddyfile.
- **Cert before DNS:** if juicy-j is switched before the Route 53 record exists, Caddy retries ACME in the background; Hydra's vhost must keep serving. Rollout order in Task 5 avoids it.
- **juicy-j asking itself:** juicy-j has `t11s.caches.enable`, but must not list its own cache: its builds, Hydra's included, would depend on the cache answering. The module leaves the URL out where `services.harmonia.cache.enable` is set (changed after the final review; the first version of this plan left it in).

---

### Task 1: Move Caddy into `caddy.nix`

**Files:**
- Create: `systems/x86_64-linux/juicy-j/caddy.nix`
- Modify: `systems/x86_64-linux/juicy-j/hydra.nix` (the `services.caddy` block and the `networking.firewall.allowedTCPPorts = [ 443 ];` line)
- Modify: `systems/x86_64-linux/juicy-j/default.nix` (`imports`)

**Interfaces:**
- Produces: a Caddy snippet named `internal_tls`. Any vhost on juicy-j gets a turing-issued cert with `import internal_tls` in its `extraConfig`.

- [ ] **Step 1: Record the current rendered Caddyfile**

Run: `nix eval --raw .#nixosConfigurations.juicy-j.config.services.caddy.configFile > $SCRATCH/caddyfile-before.path` and note `virtualHosts` names with
`nix eval --json .#nixosConfigurations.juicy-j.config.services.caddy.virtualHosts --apply builtins.attrNames`
Expected: `["hydra.ts.t11s.net, hydra.lan"]`

- [ ] **Step 2: Create `caddy.nix`**

It owns exactly: `services.caddy.enable = true`; `services.caddy.globalConfig` with `acme_ca https://turing.lan/acme/acme/directory`; `services.caddy.extraConfig` defining the snippet below; `networking.firewall.allowedTCPPorts = [ 443 ]`. Add a header comment saying vhosts live with their services and import the snippet.

```
(internal_tls) {
  tls {
    issuer acme {
      disable_http_challenge
    }
  }
}
```

- [ ] **Step 3: Trim `hydra.nix`**

`services.caddy` there becomes only `virtualHosts."hydra.ts.t11s.net, hydra.lan".extraConfig` = `import internal_tls` + `reverse_proxy 127.0.0.1:3001`. Remove the 443 firewall line (the gRPC `interfaces` rule stays). Add `./caddy.nix` to `imports` in `default.nix`, before `./hydra.nix`.

- [ ] **Step 4: Verify**

`git add` the new file, then:
Run: `nix eval --json .#nixosConfigurations.juicy-j.config.services.caddy.virtualHosts --apply builtins.attrNames`
Expected: `["hydra.ts.t11s.net, hydra.lan"]`
Run: `nix eval --json .#nixosConfigurations.juicy-j.config.networking.firewall.allowedTCPPorts`
Expected: contains `443`
Run: `nix build --no-link --print-out-paths .#nixosConfigurations.juicy-j.config.services.caddy.configFile` and `cat` it (a single small file, not a system build).
Expected: the snippet is defined before the site block; the site block has `import internal_tls` and `reverse_proxy 127.0.0.1:3001`; `acme_ca` is in the global block.

- [ ] **Step 5: Commit** — `juicy-j: caddy gets its own file`

### Task 2: harmonia on juicy-j

**Files:**
- Create: `systems/x86_64-linux/juicy-j/cache.nix`
- Modify: `systems/x86_64-linux/juicy-j/default.nix` (`imports`)
- Modify: `systems/x86_64-linux/juicy-j/CLAUDE.md`

**Interfaces:**
- Consumes: the `internal_tls` snippet from Task 1.
- Produces: `https://cache.ts.t11s.net`, a binary cache whose paths carry `juicy-j-1` (and, for swaine-built paths, `swaine-1`) signatures.

- [ ] **Step 1: Create `cache.nix`**

```nix
services.harmonia.cache = {
  enable = true;
  signKeyPaths = [ "/var/lib/nix-signing/juicy-j-1.sec" ];
  settings = {
    bind = "127.0.0.1:5000";
    priority = 50;
  };
};
services.caddy.virtualHosts."cache.ts.t11s.net".extraConfig = ''
  import internal_tls
  reverse_proxy 127.0.0.1:5000
'';
```

Use the `services.harmonia.cache.*` names (the un-nested ones are renamed aliases in this nixpkgs). Comments to include: why priority 50 (cache.nixos.org at 40 is asked first; the home uplink serves only what upstream lacks), and that the key is the one `nix.settings.secret-key-files` in `default.nix` uses, so clients need no new public key. Add `./cache.nix` to `imports` after `./hydra.nix`.

- [ ] **Step 2: Verify**

Run: `nix eval --json .#nixosConfigurations.juicy-j.config.services.caddy.virtualHosts --apply builtins.attrNames`
Expected: `["cache.ts.t11s.net","hydra.ts.t11s.net, hydra.lan"]`
Run: `nix eval --json .#nixosConfigurations.juicy-j.config.systemd.services.harmonia.serviceConfig.LoadCredential`
Expected: a credential whose source is `/var/lib/nix-signing/juicy-j-1.sec`
Run: `nix eval --json .#nixosConfigurations.juicy-j.config.services.harmonia.cache.settings`
Expected: `bind` is `127.0.0.1:5000`, `priority` is `50`
Run: `nix eval --json .#nixosConfigurations.juicy-j.config.networking.firewall.allowedTCPPorts`
Expected: does not contain `5000`

- [ ] **Step 3: Document**

One paragraph in `systems/x86_64-linux/juicy-j/CLAUDE.md` after the Hydra section: what serves the cache, the name, the signing key, that `caddy.nix` holds the shared Caddy config and the `internal_tls` snippet, and that the DNS record is in `~/src/cloud-infra/terraform/juicy-j-cache.tf`. Fix the existing `hydra.nix`-centric wording only where it would now be wrong.

- [ ] **Step 4: Commit** — `juicy-j: serve the store with harmonia at cache.ts.t11s.net`

### Task 3: Clients

**Files:**
- Modify: `modules/nixos/caches/default.nix`
- Modify: `modules/nixos/remotebuilder/CLAUDE.md` (one sentence pointing at the HTTPS cache next to the `ssh-ng` substituter paragraph)

- [ ] **Step 1: Add the substituter and timeout**

Append `"https://cache.ts.t11s.net"` to `nix.settings.substituters` with a comment (juicy-j's store over harmonia; Hydra keeps `master`'s closures there). Set `nix.settings.connect-timeout = 5;` with a comment saying it is what keeps a host off the tailnet from stalling. Update the `# the builders' own stores` comment on the keys to say they also verify the harmonia cache.

- [ ] **Step 2: Verify**

Run, for each of `earl`, `freddie-kane`, `swaine`, `juicy-j`:
`nix eval --json .#nixosConfigurations.<host>.config.nix.settings --apply 's: { inherit (s) connect-timeout; subs = s.substituters; }'`
Expected: `connect-timeout` is `5`; `subs` contains `https://cache.ts.t11s.net`; hosts with `t11s.remotebuild.hosts` still list their `ssh-ng://` entries.
Run: `statix check`
Expected: no new warnings.

- [ ] **Step 3: Commit** — `caches: substitute from cache.ts.t11s.net`

### Task 4: DNS record (other repo)

**Files:**
- Create: `~/src/cloud-infra/terraform/juicy-j-cache.tf`

- [ ] **Step 1: Write `juicy-j-cache.tf`**

Copy `terraform/hydra.tf` with `hydra` → `cache` in the comment, both resource names (`juicy_j_cache_a`, `juicy_j_cache_aaaa`) and both `name` values (`"cache.${var.ts_dns_zone}"`). Same provider, zone, TTL 60, and `local.juicy_j_tailnet_v4` / `_v6`.

- [ ] **Step 2: Verify**

Run (in `~/src/cloud-infra/terraform`): `terraform fmt -check juicy-j-cache.tf`, and `terraform validate` if the directory is initialised.
Expected: clean. Do not `plan` against live state or `apply`.

- [ ] **Step 3: Leave it uncommitted** for burke to review and apply; say so in the handoff.

### Task 5: Rollout (burke runs these)

- [ ] `terraform apply` in `~/src/cloud-infra/terraform`; then `dig +short cache.ts.t11s.net` returns juicy-j's tailnet IP.
- [ ] Switch juicy-j. Then:
  - `curl -fsS https://cache.ts.t11s.net/nix-cache-info` shows `StoreDir: /nix/store` and `Priority: 50`.
  - `curl -fsSI https://hydra.ts.t11s.net` still answers.
- [ ] From another host: `nix path-info --store https://cache.ts.t11s.net "$(curl -fsSL -H 'Accept: application/json' https://hydra.ts.t11s.net/job/all-the-nix/master/nixos.earl/latest-finished | jq -r .buildoutputs.out.path)"` prints the path.
- [ ] Switch earl at home. Then, with tailscale down on earl, build something no cache has, so the dead cache is really asked (`nixpkgs#hello` is answered by cache.nixos.org and proves nothing):
  `nix build --no-link --impure --expr 'derivation { name = "probe"; system = builtins.currentSystem; builder = "/bin/sh"; args = [ "-c" "echo $RANDOM > $out" ]; }'`
  It warns that the cache is disabled, within about 25 seconds, and still builds.
