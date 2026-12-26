<p align="center"><img src="assets/logo.svg" alt="patto.nvim" width="400"></p>

# patto.nvim

> See it. Tap it. Land.

Press a key to label the words you can see, then press a label to jump. No search query needed.

![Patto jumps to a word, across splits, and to a character](assets/demo.gif)

## Install

Requires Neovim 0.12 or later.

With [rvpm](https://github.com/yukimemi/rvpm) 3.48.0 or later:

```sh
rvpm add yukimemi/patto.nvim --no-lazy --no-ai --setup '{}'
```

Or in `config.toml`:

```toml
[[plugins]]
url = "https://github.com/yukimemi/patto.nvim"
setup = {}
```

With `setup = {}`, rvpm detects the `patto` module and calls `setup()` to install the default mappings. Don't also call `setup()` in a hook.

Or with [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "yukimemi/patto.nvim", opts = {} }
```

## Default Normal-mode keys

| Key | Action |
| --- | --- |
| `s` | Label visible word starts in the current window. |
| `<leader>s` | Label word starts across the current tab's splits, excluding floating windows. Choosing a label also focuses its window. |
| `S` | Read one literal, case-sensitive character, then label its visible occurrences in the current window. |
| `<Esc>` | Cancel without moving the cursor or changing focus. |

Nearby targets get one-key labels; other targets get two-key labels where they fit. Both keys are shown from the start. Split mode shares one set of labels and gives each split with candidates a one-key label while slots last. Closed folds and horizontally clipped word starts are skipped. Word matching uses the buffer's `iskeyword`.

`setup()` replaces the normal `s` and `S` keys. Change or disable any mapping:

```lua
require("patto").setup({
  jump = "<leader>j",
  jump_all = "<leader>J",
  jump_char = false,
})
```

Set `visual_mode = true` in `setup()` to use the same `jump` and `jump_char` keys in Visual mode. For example, with the default keys, press `v`, then `s` and a label to extend the selection to that word start. Use `V` for linewise selection. `visual_mode` defaults to `false`, leaving Visual mappings alone. `jump_all` stays Normal-mode only.

For custom mappings, use `require("patto").jump`, `jump_all`, or `jump_char` as the callback. Set the `PattoLabel` highlight group to customize label colors.

## Tests

From the plugin directory:

```sh
nvim -u NONE -l scripts/run_tests.lua tests/test_ui.lua
```

Run [Regenerate demo GIF](https://github.com/yukimemi/patto.nvim/actions/workflows/demo-gif.yml) on `main` to record a fresh GIF and open a PR with the result.
