"""Desktop notification for new replies in our threads.

lore-watch-sync calls run() after each sync when the config has
notify.enable. It selects what `lore-new replies --since <window>` would list
(cli.reply_terms: messages in the ours = true searches that are not from
ownAddresses), drops the Message-IDs already notified, and sends one
notification for the rest with `notify-send`: how many, and sender, subject
and Message-ID of the first few.

State: <stateDir>/notified.json, {"created": epoch, "seen": {msgid: date}}.
If it does not exist yet (first run after enabling), every current reply is
recorded as seen and nothing is sent, so turning it on doesn't flood. The
window (14 days by default) keeps old mail quiet too: a reply that a thread
search back-fills with an older Date, or a new `ours` search that pulls in an
old thread, is older than the window and never notifies. Seen entries older
than the window are pruned.

A failed notify-send (no session bus, e.g. no graphical login) is logged and
those messages stay unseen, so the next run tries again. It never fails the
sync.
"""

from __future__ import annotations

import json
import os
import subprocess
import time
from pathlib import Path
from typing import Callable

from . import cli
from .config import Config

# How many messages the notification names; the rest are "+N more".
SHOW = 3

# send(summary, body); raises on failure.
Sender = Callable[[str, str], object]


class NotifyError(Exception):
    pass


def state_path(cfg: Config) -> Path:
    return cfg.state_dir / "notified.json"


def read_state(cfg: Config) -> dict | None:
    try:
        st = json.loads(state_path(cfg).read_text())
    except (FileNotFoundError, json.JSONDecodeError):
        return None
    if not isinstance(st, dict) or not isinstance(st.get("seen"), dict):
        return None
    return st


def write_state(cfg: Config, st: dict) -> None:
    p = state_path(cfg)
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_suffix(".tmp")
    tmp.write_text(json.dumps(st, sort_keys=True, indent=1) + "\n")
    tmp.replace(p)


def pending(cfg: Config, now: float | None = None) -> list[dict]:
    """Replies in our threads within the window (cli.collect rows, oldest first)."""
    lo = cli.since_epoch(cfg.notify_window, now)
    q = " AND ".join([f"date:@{lo}..", *cli.reply_terms(cfg)])
    return cli.collect(cfg, q)


def message(rows: list[dict]) -> tuple[str, str]:
    """Summary and body of the notification for these rows."""
    n = len(rows)
    summary = f"lore: {n} new {'reply' if n == 1 else 'replies'} in your threads"
    lines = []
    for r in rows[-SHOW:][::-1]:  # newest first
        lines.append(f"{r['from']}: {r['subject']}")
        lines.append(f"  lore-new show '{r['msgid']}'")
    if n > SHOW:
        lines.append(f"+{n - SHOW} more")
    lines.append(f"lore-new replies --since {day(rows[0]['timestamp'])}")
    return summary, "\n".join(lines)


def day(ts: float) -> str:
    return time.strftime("%Y-%m-%d", time.localtime(ts))


def escape(text: str) -> str:
    # Notification daemons may treat the body as markup (subjects carry & and <>).
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def notify_send(summary: str, body: str) -> None:
    """libnotify's notify-send. A systemd user service normally has
    DBUS_SESSION_BUS_ADDRESS; fall back to the standard socket if not."""
    env = dict(os.environ)
    if not env.get("DBUS_SESSION_BUS_ADDRESS"):
        rt = env.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
        if os.path.exists(f"{rt}/bus"):
            env["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={rt}/bus"
    try:
        p = subprocess.run(
            ["notify-send", "--app-name=lore-watch", "--icon=mail-unread",
             "--category=email.arrived", summary, escape(body)],
            env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, text=True, timeout=30,
        )
    except (OSError, subprocess.TimeoutExpired) as e:
        raise NotifyError(str(e)) from None
    if p.returncode != 0:
        raise NotifyError(f"notify-send exited {p.returncode}: {p.stdout.strip()}")


def run(cfg: Config, send: Sender = notify_send, now: float | None = None,
        log: Callable[[str], None] = print) -> list[str]:
    """Notify about unseen replies; returns the Message-IDs notified."""
    now = time.time() if now is None else now
    if not cfg.ours:
        return []
    try:
        rows = pending(cfg, now)
    except SystemExit as e:  # cli reports notmuch/config trouble this way
        log(f"notify: could not list replies: {e}")
        return []
    st = read_state(cfg)
    if st is None:
        st = {"created": round(now),
              "seen": {r["msgid"]: r["timestamp"] for r in rows}}
        write_state(cfg, st)
        log(f"notify: first run, {len(rows)} existing replies recorded as seen")
        return []
    seen: dict = st["seen"]
    new = [r for r in rows if r["msgid"] not in seen]
    # Drop entries that have left the window: their Date can't come back in.
    lo = cli.since_epoch(cfg.notify_window, now)
    pruned = {m: t for m, t in seen.items() if not isinstance(t, (int, float)) or t >= lo - 86400}
    if new:
        summary, body = message(new)
        try:
            send(summary, body)
        except Exception as e:  # noqa: BLE001 - never fail the sync over this
            log(f"notify: {len(new)} new replies, notification failed "
                f"(retried next run): {e}")
            new = []
        else:
            log(f"notify: sent: {summary}: "
                + ", ".join(f"<{r['msgid']}>" for r in new))
            for r in new:
                pruned[r["msgid"]] = r["timestamp"]
    if new or pruned != seen:
        st["seen"] = pruned
        write_state(cfg, st)
    return [r["msgid"] for r in new]
