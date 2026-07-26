#!/bin/sh
# herdr Oz plugin - dispatch a Warp Oz agent task in a sibling pane.
#
# Prompt source: the focused pane's selected text (HERDR_PLUGIN_CONTEXT_JSON).
# Invoke:  herdr plugin action invoke herdr.oz.run        --plugin herdr.oz
#          herdr plugin action invoke herdr.oz.run-cloud  --plugin herdr.oz
# Bind a key to the action in config.toml to run Oz on the selected text.
#
# Oz is one-shot (`oz agent run --prompt`), so each invocation runs one task in
# its own pane and returns to the shell prompt when done. Herdr does not detect
# Oz as a native agent kind, so this plugin launches and monitors it via panes
# only.
#
# Environment knobs:
#   OZ_OUTPUT_FORMAT  --output-format passed to oz (pretty|text|json|ndjson).
#                       Default: pretty. Try `text` for a less cluttered pane, or
#                       `json` to emit a parseable NDJSON event stream you can
#                       redirect to a file and read back with jq.
#   OZ_NAME           --name passed to oz, labeling the run in `oz run list`.
#                       Default: herdr-oz.
#   OZ_CAPTURE_DIR    If set (local `run` only), switch to capture mode: force
#                       --output-format json, redirect the pane's oz output to
#                       `<dir>/<name>-<ts>-<pid>.ndjson`, and write the exit code
#                       to a sibling `.exit` file. The plugin then prints
#                       machine-readable paths (oz_capture_ndjson / _exit / _pane)
#                       so a driver can poll the `.exit` file for completion and
#                       jq-parse the `.ndjson` without scraping the pane. Cloud
#                       runs are async, so capture mode does not apply there.

set -eu

HERDR="${HERDR_BIN_PATH:-herdr}"
mode="${1:-run}"   # "run" -> oz agent run ; "cloud" -> oz agent run-cloud

command -v oz >/dev/null 2>&1 || {
  echo "herdr.oz.$mode: \`oz\` not found on PATH. Install the Warp Oz CLI first." >&2
  exit 1
}

# Parse the plugin context JSON for the selected-text prompt and the focused pane cwd.
prompt=""
cwd="$PWD"
if [ -n "${HERDR_PLUGIN_CONTEXT_JSON:-}" ] && command -v python3 >/dev/null 2>&1; then
  eval "$(printf '%s' "${HERDR_PLUGIN_CONTEXT_JSON}" | python3 -c '
import json, sys, shlex
d = {}
try:
    d = json.load(sys.stdin)
except Exception:
    pass
print("prompt=" + shlex.quote((d.get("selected_text") or "").strip()))
c = d.get("focused_pane_cwd") or ""
if c:
    print("cwd=" + shlex.quote(c))
')"
fi

if [ -z "$prompt" ]; then
  echo "herdr.oz.$mode: no prompt. Select the task text in a pane, then invoke this action." >&2
  exit 1
fi

# Split a sibling pane beside the focused one; preserve cwd; keep focus on the caller.
split="$("$HERDR" pane split --current --direction right --cwd "$cwd" --no-focus)" || {
  echo "herdr.oz.$mode: pane split failed" >&2
  exit 1
}
pane="$(printf '%s' "$split" | python3 -c 'import json,sys;print(json.load(sys.stdin)["result"]["pane"]["pane_id"])')"

# Single-quote-escape the prompt, then dispatch oz in the new pane.
esc="$(printf '%s' "$prompt" | sed "s/'/'\\\\''/g")"
fmt="${OZ_OUTPUT_FORMAT:-pretty}"
name="${OZ_NAME:-herdr-oz}"
capture_dir="${OZ_CAPTURE_DIR:-}"

if [ "$mode" = "cloud" ]; then
  # Cloud runs are dispatched async; their result is fetched later via
  # `oz run get <id>` / `oz run message watch`, not by capturing pane stdout.
  oz_cmd="oz agent run-cloud --output-format '$fmt' --name '$name' --prompt '$esc'"
  "$HERDR" pane run "$pane" "$oz_cmd"
  echo "oz dispatched in pane $pane (cloud, fmt=$fmt, name=$name)"
  echo "$pane"
elif [ -n "$capture_dir" ]; then
  # Capture mode (local): json to a file + exit-code sentinel for a driver to poll.
  mkdir -p "$capture_dir"
  base="$capture_dir/${name}-$(date +%Y%m%d-%H%M%S)-$$"
  ndjson="$base.ndjson"
  exitfile="$base.exit"
  oz_cmd="oz agent run --output-format json --name '$name' --prompt '$esc' > '$ndjson' 2>&1; printf '%s\n' \$? > '$exitfile'"
  "$HERDR" pane run "$pane" "$oz_cmd"
  echo "oz_capture_pane=$pane"
  echo "oz_capture_ndjson=$ndjson"
  echo "oz_capture_exit=$exitfile"
else
  oz_cmd="oz agent run --output-format '$fmt' --name '$name' --prompt '$esc'"
  "$HERDR" pane run "$pane" "$oz_cmd"
  echo "oz dispatched in pane $pane (run, fmt=$fmt, name=$name)"
  echo "$pane"
fi
