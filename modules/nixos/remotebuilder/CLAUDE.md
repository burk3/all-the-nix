# remotebuilder

Two complementary modes via the same module:

- `serveBuilds = true` — this host **accepts** inbound builds. Exposes a `remotebuild` user/key for clients to connect with.
- `hosts = [ ... ]` — this host **delegates** builds to the listed builders.

Per-builder parameters (addresses, system, max-jobs, supportedFeatures, etc.) are hardcoded in the module's `hostConfigs` table, keyed by short name. To add a new builder, add it there first; clients then refer to it by that name in `hosts = [ ... ]` (an enum, so a typo fails evaluation).

Each builder has two `addresses`, `lan` (`<host>.lan`) and `tailnet` (`<host>.dab-ling.ts.net`). A client reaches every builder by the one for its `t11s.remotebuild.network`, which defaults to `tailnet` on laptops (they roam) and `lan` on everything else. Everything derived from a builder uses that name: the machines entry and the ssh_config timeout block.

Builds go over `ssh-ng`. A builder's ssh host key is either pinned in `hostConfigs.<host>.publicHostKey` (base64, used by the machines entry) or left `null`. A `null` key means ssh falls back to `/etc/ssh/ssh_known_hosts`, which trusts the t11s CA for `*.dab-ling.ts.net` (internalCA module), so the builder must have a CA-signed host cert (`t11s-sign-host-key`). swaine works this way.

The `remotebuild` user authorizes `clientKeys`: root's `/root/.ssh/remotebuild` on each client. Hydra does not use this path: its builders dial in to the queue runner over gRPC (`t11s.hydraBuilder`).

A `Host` block in the client's system `ssh_config` sets a 5 second connect timeout so an unreachable builder does not hang builds.

This module only delegates **builds**. Clients do not substitute from the builders over `ssh-ng` (they did until 2026-12). Prebuilt paths come from `https://cache.ts.t11s.net`, juicy-j's store served by harmonia, which every `t11s.caches` host uses whether or not it lists a builder here (see `systems/x86_64-linux/juicy-j/CLAUDE.md`). Hydra keeps the closures of `master` built there, swaine's aarch64 builds included, which is what makes `nh os switch` on a client fetch instead of build. A path that exists only in swaine's store is not substitutable; a client gets it by building, which the builder answers at once.
