# shellcheck shell=bash
# Sourced by the fakes. Finds the real binary, skipping this directory, so a
# pass-through fake does not re-exec itself.
#
# The fakes are deliberately pass-through by default: the tests still want a
# real rsync copy and a real sha256 digest. Failure is injected per case by
# environment variable, never by redefining a shell function, so the tool is
# driven only from outside. See README.md.

FAKES_DIR="$(cd "$(dirname "$0")" && pwd)"

# real NAME [ARG...] — run the first NAME on PATH that is not one of our fakes
real() {
  local me="$1"; shift
  local d
  local IFS=:
  for d in $PATH; do
    [ -n "$d" ] || d=.
    [ "$d" = "$FAKES_DIR" ] && continue
    if [ -x "$d/$me" ] && [ ! -d "$d/$me" ]; then
      exec "$d/$me" "$@"
    fi
  done
  printf 'fake %s: no real %s found on PATH\n' "$me" "$me" >&2
  return 127
}

# log_call NAME ARG... — append an invocation to $FAKE_LOG, if the case asked
# for one. Lets a test assert on how the tool called out, instead of reaching
# inside it.
log_call() {
  [ -n "${FAKE_LOG:-}" ] || return 0
  { mkdir -p "$(dirname "$FAKE_LOG")" && printf '%s\n' "$*" >> "$FAKE_LOG"; } 2>/dev/null || true
}
