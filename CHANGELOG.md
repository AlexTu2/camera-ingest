# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.1] - 2026-12-25

A patch release: one bug fix in the script, no change to how it is used or to
anything it writes. Upgrading is just replacing the file. It is also the first
release that says what you may do with it.

### Added

- `LICENSE`: GNU General Public License v3.0 or later, copyright Alex Tu. Until
  now the repository was public with no terms at all, which grants nothing
  beyond viewing and forking on GitHub and — the part that matters for a tool
  that tells you a card is safe to erase — carried no written warranty
  disclaimer. The programs each carry the notice and an
  `SPDX-License-Identifier: GPL-3.0-or-later` line, because `ingest-footage.sh`
  is self-contained and gets copied on its own, and a copy travelling without
  the notice would give no sign of the copyleft.

### Fixed

- The script no longer dies when `$USER` is not set. `NAS_USER="$USER"` was
  read under `set -euo pipefail`, so in any context without `$USER` in the
  environment — a systemd unit without PAM, cron, `env -i`, a bare container
  or `su` shell — it exited on that line before it could even print why. The
  value is now filled in from the passwd database with `id -un`, which also
  covers the two other reads (`MEDIA_ROOT` and `CARD_GLOBS`). Covered by
  `t_runs_without_user`, which fails against the previous version.

### Changed

- CI checks out with `actions/checkout@v7`. v4 ran on Node 20, which the
  runners force onto 24 and warn about on every run; v5 was the first major on
  Node 24, and v7 is the current one. Affects the workflow only — the tool and
  the suites are untouched.

## [1.0.0] - 2026-12-24

First released version of the tool, after it had already been in daily use on a
long trip: camera card -> laptop staging -> NAS, resumable, and verified by checksum
at every hop so you can answer one question before formatting a card — is every
clip on it provably somewhere else?

### Added

- `ingest-footage.sh`, the whole pipeline as one Bash script with per-step
  subcommands: `detect`, `stage`, `verify`, `link`, `push`, `verify-remote`,
  `run`, `status`, `camera`, `format-check`, `trust-network`, `prune` and
  `watch`. No dependencies beyond rsync, OpenSSH and sha256sum.
- Batch-based, resumable ingest. Each card copy becomes a dated batch with its
  own `.ingest/` folder holding a `manifest.sha256` and the marker files
  (`staged.ok`, `checked.ok`, `pushed.ok`, `verified.ok`, `flattened.ok`,
  `pruned.ok`) every step reads before doing work. Re-running after an
  unplugged camera, a dropped link or a reboot picks up where the last run
  stopped, down to the middle of a multi-gigabyte file. Re-staging the same
  card with the same `--label` holds only what earlier finished batches don't
  already have unchanged.
- Checksum verification at each hop, not size comparison. The sha256 manifest
  is built from the staged copy, checked back against the card, and re-checked
  on the NAS over SSH, so a bad card read or a silently truncated file is
  caught rather than mistaken for a complete one. The camera's own index files
  (`DCIM/*.list`, `MISC/dcf_management.db`) are excluded from card-vs-copy
  checks because the camera rewrites them on every recording.
- Parallel rsync-over-SSH push, built for a high-latency link where one TCP
  stream cannot fill the pipe. `PUSH_STREAMS=auto` starts with one stream,
  measures the real rate every `PUSH_PROBE_SECS`, and adds a stream while each
  one still adds at least `PUSH_GAIN_PCT` (15%), up to `PUSH_MAX_STREAMS` (8);
  each step is judged on the mean of two windows so one dip can't decide it, a
  stream that added nothing is retired, and every `PUSH_REPROBE_SECS` (10 min)
  it re-tests one more stream because such links drift. `--streams N` fixes the
  count; `--streams 1`, `--dry-run` or a non-zero `--bwlimit` use a single
  stream.
- `format-check`, the safety gate: per mounted camera storage, it confirms file
  by file that everything there is verified on the NAS, and otherwise names the
  files that aren't yet. The "safe to format" notification comes from this
  check, not from the push having finished.
- `prune`, which frees laptop space only. It takes a batch only if that batch
  is verified (and flattened, when `NAS_FLATTEN_TO` is set), asks the NAS right
  then for every footage file at the right size, and keeps anything it can't
  confirm. It deletes the laptop batch folder and the batch's links in
  `LOCAL_FLAT_DIR`, and leaves `.ingest/` with the manifest, the markers and
  `stubs/` — one empty sparse stand-in per clip carrying its size, mode and
  mtime — so a pruned batch still counts as copied and `format-check` still
  counts its clips.
- Network guard before every push. Uploads hold (exit 3, with the reason in a
  notification) when Tailscale isn't running, the connection is marked metered,
  or the network isn't listed in `~/.config/footage-ingest/trusted-networks`;
  `trust-network` adds the current one. If the NAS doesn't answer, Tailscale is
  reset once.
- GTK tray app `footage-tray.py` (GTK3 + AyatanaAppIndicator3, `gi`-mocked in
  the tests), reading the state the script writes to
  `$XDG_RUNTIME_DIR/footage-ingest/state`. Colour-coded icon with an upload
  progress ring, two status lines, and — only when the run is stuck — the one
  button that unsticks it. It also shows whether the camera can be unplugged
  (from the script's phase and whether any rsync or sha256sum still holds files
  open on it), offers *Eject camera*, and keeps *Backup history*, a live log,
  a home-connection test and a *What each option does* help panel under *More*.
  Where it can tell the cause of a hold has cleared, it resumes the upload
  itself, rate-limited per reason so a flapping link can't retry in a loop.
- Desktop notifications at each milestone (safe to unplug, paused and why,
  safe to format, failed), each also kept under *Recent messages* in the tray;
  optional phone alerts by setting `NOTIFY_NTFY` to an ntfy topic URL.
- systemd user units: `footage-ingest.path` and `footage-ingest.service` to run
  `watch` whenever camera storage mounts, `footage-tray.service` to start the
  tray with the desktop, and `immich-tag.service` with `immich-tag.timer` for
  hourly tagging.
- Optional flat layouts: `LOCAL_FLAT_DIR` hard-links every staged clip into one
  folder to edit from (no extra space, batch folders stay as the record of what
  is already held), and `NAS_FLATTEN_TO` moves a verified batch's clips loose
  into one NAS folder, dropping a same-named clip only when its sha256 matches
  and reporting any other clash as a conflict to resolve by hand.
- [Immich](https://immich.app) helpers, separate from the backup itself:
  `immich-tag.sh` maintains `<root>/Video`, `<root>/Photo` and `<root>/Edited`
  tags on the external library, and `immich-sidecars.py` writes missing
  `filename.ext.xmp` sidecars beside indexed media so tags survive a read-only
  library mount. Neither rewrites media or an existing sidecar.
- `footage-ingest.conf` with every setting and what it is for, read from
  `$FOOTAGE_CONF`, `~/.config/footage-ingest.conf` or alongside the script.
- Tests that never touch real data: `tests/run-tests.sh` drives the pipeline
  end to end against a fake card, stage and NAS in a temporary sandbox with
  its own config, `HOME` and `XDG_RUNTIME_DIR`, the Python
  unittest suite covers the tray, and `test-controller.sh` simulates capped,
  noisy and drifting links for the parallel-stream controller.
- `tests/fakes/`, stand-in executables for `ssh`, `rsync`, `sha256sum`,
  `tailscale`, `nmcli` and the rest, put first on `PATH` so the cases drive the
  tool through its command line, config and environment instead of sourcing it
  and redefining its functions. Pass-through by default, with failure injected
  per case by `FAKE_*` variables. 28 of the 35 cases now work this way, so they
  describe behaviour rather than one implementation; `tests/fakes/README.md`
  documents the seam and `tests/run-tests.sh` lists the seven that still reach
  inside and what each would need.
- GitHub Actions workflow running both suites on every push and pull request,
  plus ShellCheck as a report-only step.
- `README.md` for usage, `CLAUDE.md` for the environment, the decisions behind
  the design and the bugs real use turned up, and a tray menu screenshot.

### Security

- Nothing is ever deleted from the camera card by code, deliberately. There is
  no delete path for the card anywhere in the script — `prune` touches only
  laptop copies, never the card and never the NAS. Card erasure is a manual,
  in-camera step once `format-check` reports every clip verified on the NAS,
  and the whole tool exists to make that one decision safe.

### Fixed

- Hashing and card-vs-copy checks no longer fail spuriously on the camera's
  index files, which change on every recording.
- `stage` refuses any batch containing an all-zero footage file, and prune
  stubs copy each clip's mode, after an rsync `--compare-dest` mode mismatch
  once made the destination by copying the stub instead of reading the card.
- `verify-remote` and `prune` feed their batch list in on fd 3, because the
  `ssh` calls inside those loops read stdin. While the list came in on stdin,
  the first batch's `ssh` ate the rest of it and only that batch was ever
  verified — with exit 0.
- The progress parser accepts both `--info=progress2` byte-count forms, with
  and without the `B` suffix that rsync 3.5.1-3 added.
- `.gitattributes` pins the working tree to LF and marks the PNG binary. A
  checkout that applied CRLF to tracked files broke the script outright: bash
  read `set -euo pipefail\r` as an invalid option name and died on line 12.
