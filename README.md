# herdr-oz

A [Herdr](https://herdr.dev) plugin that runs [Warp Oz](https://www.warp.dev/oz) (`oz`) agent tasks in a sibling pane, using the focused pane's selected text as the prompt.

Oz is **one-shot**: `oz agent run --prompt` runs one task and exits. Herdr does not recognize Oz as a native agent kind, so this plugin launches and monitors it via panes only - no `agent list` entry, no lifecycle state.

## Install

```bash
herdr plugin install cdpath/herdr-oz
```

Requires Herdr >= 0.7.0, the `oz` CLI on `PATH`, and `python3`.

## Actions

| Action | Runs | Description |
|---|---|---|
| `herdr.oz.run` | `oz agent run` | Run an Oz task locally on the selected text |
| `herdr.oz.run-cloud` | `oz agent run-cloud` | Run an Oz task in the cloud on the selected text |

## Use

Select the task text in a pane, then invoke an action:

```bash
herdr plugin action invoke herdr.oz.run        --plugin herdr.oz   # local
herdr plugin action invoke herdr.oz.run-cloud  --plugin herdr.oz   # cloud
```

Or bind a key to `herdr.oz.run` in your Herdr `config.toml` to run Oz on the selection with one keystroke.

The plugin splits a sibling pane beside the focused one (preserving its cwd, keeping focus on the caller), dispatches Oz there, and prints the pane id it ran in.

## Configuration (environment variables)

| Variable | Default | Purpose |
|---|---|---|
| `OZ_OUTPUT_FORMAT` | `pretty` | `--output-format` passed to `oz` (see below) |
| `OZ_NAME` | `herdr-oz` | `--name` label, shown in `oz run list` |
| `OZ_CAPTURE_DIR` | _unset_ | If set, local `run` switches to capture mode (see below) |

```bash
OZ_OUTPUT_FORMAT=text herdr plugin action invoke herdr.oz.run --plugin herdr.oz
```

### Output formats

`oz` supports four output formats via `--output-format` (or `OZ_OUTPUT_FORMAT`):

| Format | What the pane shows | Use when |
|---|---|---|
| `pretty` (default) | Full agent UI: reasoning, tool calls, status lines | Watching the agent work / debugging |
| `text` | Plain text - Run ID header + the agent's output, no UI chrome | Cleaner pane for a human watching |
| `json` | NDJSON event stream, one JSON object per line | Programmatic capture / orchestration |
| `ndjson` | Explicit streaming variant of `json` | Same |

For machine consumption, use `json` and redirect to a file. Each line is an event; the agent's final text is on events with `"type":"agent"`:

```jsonl
{"type":"system","event_type":"run_started","run_id":"019f9...","run_url":"https://oz.warp.dev/runs/019f9..."}
{"type":"system","event_type":"conversation_started","conversation_id":"..."}
{"type":"agent","text":"<the answer>\n"}
```

Parse it with `jq`:

```bash
# the agent's final message
jq -rs 'map(select(.type=="agent")) | last | .text // empty' run.ndjson
# the run id (for follow-up queries)
jq -rs 'map(select(.event_type=="run_started")) | first | .run_id // empty' run.ndjson
```

### Capture mode (for drivers / orchestration)

Reading a pane (even in `json`) is lossy and token-heavy. Set `OZ_CAPTURE_DIR` to switch the **local `run`** action into capture mode: the pane runs `oz agent run --output-format json` redirected to a file, plus an exit-code sentinel, and the plugin prints machine-readable paths. A driver polls the `.exit` file for completion, then `jq`-parses the `.ndjson` - no pane scraping, no sentinel/echo collision.

```bash
OZ_CAPTURE_DIR=/tmp/ozfleet herdr plugin action invoke herdr.oz.run --plugin herdr.oz
# prints:
#   oz_capture_pane=wP:p3
#   oz_capture_ndjson=/tmp/ozfleet/herdr-oz-20260726-230500-12345.ndjson
#   oz_capture_exit=/tmp/ozfleet/herdr-oz-20260726-230500-12345.exit
```

Driver side:

```bash
# wait for completion (oz is synchronous, so .exit appears once it finishes)
while [ ! -f "$exitfile" ]; do sleep 0.5; done
exit_code=$(cat "$exitfile")
run_id=$(jq -rs 'map(select(.event_type=="run_started")) | first | .run_id // empty' "$ndjson")
answer=$(jq -rs 'map(select(.type=="agent")) | last | .text // empty' "$ndjson")
```

Note: capture mode applies to local `run` only. Cloud runs are async - take the `run_id` from their output and use `oz run get` / `oz run message watch` instead.

### Observability

Every run is labeled (`--name`) and queryable after the fact. Given a `run_id` (from the `run_started` event above):

```bash
oz run get <run_id> --output-format json    # run_time, cost, session link, artifacts
oz run list --limit 20                       # recent runs
```

### Notes

- Oz is one-shot: each invocation runs a single task in its own pane; there is no persistent, multi-turn session to drive through Herdr's agent lifecycle.
- Oz renders to the visible screen, so `herdr pane read --source recent-unwrapped` may return empty for an Oz pane. Use `--source visible` to read its output.
