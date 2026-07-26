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
