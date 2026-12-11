#!/bin/bash

set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd -P)/common-macos.sh"

[ "$#" -eq 0 ] || fail "The appearance editor does not accept arguments."
discover_codex_app >&2
require_macos_runtime >&2
PORT=9341
if [ -f "$STATE_PATH" ]; then
  PORT="$(state_field port)"
fi
case "$PORT" in
  ''|*[!0-9]*) fail "The appearance editor needs a verified active window." ;;
esac
[ "${#PORT}" -le 5 ] && [ "$PORT" -ge 1024 ] && [ "$PORT" -le 65535 ] \
  || fail "The appearance editor needs a verified active window."
verified_cdp_endpoint "$PORT" >&2 || fail "The appearance editor needs a verified active window."
exec "$NODE" "$INJECTOR" --edit-appearance --port "$PORT" --theme-dir "$THEME_DIR" --timeout-ms 30000
