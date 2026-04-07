# obsidianus.nvim

`obsidianus.nvim` is a CLI-first Neovim plugin for working with an Obsidian vault through the official `obsidian` command available in Obsidian v1.12+.

The plugin keeps vault resolution and note creation close to the CLI, while Neovim handles picker UI, buffer opening, and lightweight WikiLink completion.

## Requirements

- Neovim `0.10+`
- Obsidian `v1.12+` with the official `obsidian` CLI available in `$PATH`
- [telescope.nvim](https://github.com/nvim-telescope/telescope.nvim) for `:Obsidian template` and `:Obsidian find`

## Installation

Example with `lazy.nvim`:

```lua
{
  "hidetoshing/obsidianus.nvim",
  dependencies = {
    "nvim-telescope/telescope.nvim",
  },
  opts = {
    default_vault = "~/vaults/main",
    templates_dir = "Templates",
    picker = "telescope",
    notes_subdir = "notes",
  },
}
```

If you do not use `lazy.nvim`, call `require("obsidianus").setup()` yourself.

## Setup

```lua
require("obsidianus").setup({
  default_vault = "~/vaults/main",
  templates_dir = "Templates",
  picker = "telescope",
  notes_subdir = "notes",
})
```

Available options:

- `default_vault`: explicit fallback path when vault resolution fails everywhere else
- `templates_dir`: template directory name or relative path for future expansion
- `picker`: currently only `"telescope"` is supported in Phase 1
- `notes_subdir`: default relative location suggested for new note paths

## Commands

```vim
:Obsidian
:Obsidian new [path]
:Obsidian daily
:Obsidian template
:Obsidian find
:Obsidian search [query...]
:Obsidian open [path]
:Obsidian mkdir [path]
:Obsidian command [id]
```

Behavior summary:

- `:Obsidian`: resolve the vault root and `:cd` into it
- `:Obsidian new [path]`: create a note relative to the vault root, append `.md` when missing, create parent directories, then open the file in Neovim
- `:Obsidian daily`: try to resolve the daily note path via CLI and open it when possible
- `:Obsidian template`: list templates from `obsidian templates`, select one with Telescope, ask for a target path, then create and open the note
- `:Obsidian find`: scan vault markdown files locally and open a selection with Telescope
- `:Obsidian search [query...]`: run `obsidian search` and send the result to quickfix
- `:Obsidian open [path]`: open an existing vault-relative markdown note in Neovim
- `:Obsidian mkdir [path]`: create a directory relative to the vault root
- `:Obsidian command [id]`: thin wrapper around `obsidian command [id]`

## Vault Resolution Order

Vault resolution follows this priority:

1. Upward search from the current buffer path for `.obsidian`
2. `obsidian vault info=path`
3. `obsidian vaults`
4. `setup().default_vault`

The plugin validates that the resolved path exists before using it and tries to return actionable error messages when resolution fails.

## Telescope Integration

Telescope-specific code is isolated under `lua/obsidianus/telescope.lua`.

Current Phase 1 Telescope integrations:

- template picker
- note finder picker

If Telescope is not installed, the plugin still loads, but picker-based commands fail with a direct error message instead of breaking startup.

## WikiLink Completion

Phase 1 includes a lightweight completion scaffold:

- markdown note paths are cached per vault
- `[[` completion is exposed through `completefunc`
- cache refresh hooks run on `BufEnter` and `BufWritePost` for markdown files
- `[[...]]` is highlighted in markdown buffers
- `gx` jumps to a WikiLink target when the cursor is on `[[...]]`
- `gx` can jump to `[[note#Heading]]` headings when they exist
- nested heading paths such as `[[note#Parent#Child]]` are resolved
- `gx` creates missing target notes through the CLI before opening them
- `[[missing-note#Heading]]` seeds the new note with matching markdown headings
- outside WikiLinks, `gx` falls back to the existing Neovim behavior

This is intentionally minimal and meant to be replaced or extended later by a dedicated `nvim-cmp` source or richer completion flow.

## Current Limitations

- CLI behavior depends on the installed Obsidian version and local environment
- `daily` path resolution is defensive, but still limited by CLI output shape
- index synchronization is not forced on `BufWritePost`
- completion is still an initial scaffold, not a full semantic note source
- `template` and `find` currently require Telescope and do not yet fall back to `vim.ui.select`
- `search` currently favors a simple quickfix flow over richer structured rendering

## TODO

- `vim.ui.select` fallback for picker commands
- `nvim-cmp` source integration
- richer `search` result presentation
- more reliable `daily` path resolution
- WikiLink, tag, and callout UI improvements

## Tests

The repository includes a small headless Neovim test runner with mocked CLI calls.

Run it with:

```sh
nvim --headless -u NONE -i NONE -l tests/run.lua
```

Current coverage focuses on:

- `vim.system()` argument shape in the CLI wrapper
- vault resolution fallback order
- command handlers passing the expected CLI arguments
