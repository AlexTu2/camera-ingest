# tests/fakes — the stand-ins the tests put on PATH

These are real executables. `tests/run-tests.sh` puts this directory first on
`PATH` for every case, so the tool finds them through its own command lookup.
Nothing here is a shell function defined inside the tool.

That distinction is the point. The old harness sliced `ingest-footage.sh` in
half at its `# --- main ---` comment, sourced the top, and then redefined
`ssh`, `rsync` and friends in the same shell. It worked, but it could only
ever test a Bash implementation: a Python rewrite has no sourceable top half
and no shell functions to override. A case that drives the tool through its
command line, its config file, the environment and these fakes tests
*behaviour*, and will keep passing across a rewrite.

## How a case drives them

Pass-through is the default — the tests still want a real `rsync` copy and a
real sha256 digest, because verification is what the tool is for. Faking the
copy would prove nothing. Failure is injected per case by environment
variable:

| Variable | Fake | Effect |
|---|---|---|
| `SSH_FAIL=1` | `ssh` | exit 255, as real ssh does when the host is unreachable. The tool treats 255 as "not known to be broken, just not done yet". |
| `FAKE_RSYNC_KILL_ON=NAME` | `rsync` | kill -9 when a `--files-from` list mentions NAME |
| `FAKE_RSYNC_KILL_TARGET=self\|worker` | `rsync` | kill rsync itself (tool reports "N file(s) failed") or the stream process running it (tool reports "upload stopped early"). Two different paths; default `self`. |
| `FAKE_RSYNC_STALL=SECS` | `rsync` | stall each file stream, so the run can be interrupted mid-transfer |
| `FAKE_SHA256SUM_MODE=die` | `sha256sum` | exit non-zero without reading anything |
| `FAKE_SHA256SUM_DIE_CHECKING_IN=DIR`, `FAKE_SHA256SUM_DIE_LINE=PATH` | `sha256sum` | for a `-c` check run from DIR, report PATH as FAILED and die — the card read that half-finishes |
| `FAKE_SLEEP_MAX=SECS` | `sleep` | cap every sleep, so a retry loop does not take minutes |
| `FAKE_NET_CONNECTION`, `FAKE_NET_METERED` | `nmcli` | what the uplink reports to the network guard |
| `FAKE_NET_DEV` | `ip` | device name on the default route |
| `FAKE_TAILSCALE_DOWN=1` | `tailscale` | `tailscale status` fails, i.e. Tailscale is off |
| `FAKE_TAILSCALE_PATH=derp\|direct` | `tailscale` | what `tailscale ping` reports |
| `FAKE_LOG=PATH` | all | append every call, so a case can assert on how the tool called out |

Isolation between cases comes from `run_case`, which runs each one in its own
subshell. `sandbox` also unsets every variable above, which matters when a
single case is run on its own and the caller's environment already has one set.

Variables must be **exported**. A fake is a child process; `( SSH_FAIL=1;
cmd_x )` set a shell variable that only an in-process stub could see.

## Why `tailscale`, `ip` and `nmcli` are faked at all

So the tests are hermetic. Without them the network guard behaves one way on
a laptop with a real Tailscale and a default route, and another in CI with
neither. Faked, the answer is the same everywhere.

## `rm`, and the card

`rm -rf` is switched off: case sandboxes are kept on purpose so a failure can
be read afterwards, and the tool removes its own scratch dirs with `-rf`.

The `rm` fake also **refuses an absolute path argument under `$FAKE_CARD`** and
records it in `$FAKE_CARD_TRIPWIRE`, which a case can assert is absent.

Read that narrowly: it is a prefix match on the arguments, so it does not catch
a relative path with the cwd inside the card, a symlink or `..` into it, or a
deletion by something other than `rm`. The real guarantee is that the tool has
no card delete path at all — verified by reading it, not by this fake. The
tripwire is there to catch the obvious mistake, and should never fire.

## Adding one

Source `_real.sh`, which gives you `real NAME ARGS...` (execs the first
`NAME` on PATH that is not in this directory, so a pass-through fake does not
re-exec itself) and `log_call`. `_real.sh` is sourced, not run, so it has no
shebang; it carries a `shellcheck shell=bash` directive instead.
