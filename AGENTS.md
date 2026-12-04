# Agent Guidelines for nixfiles

This repository contains NixOS and Home Manager configurations using Nix flakes. It manages system and user-level configurations (including a large nvim config) for multiple hosts.

## Project Structure

```
nixfiles/
├── flake.nix              # Main flake configuration
├── modules/               # Reusable NixOS and home-manager modules
│   ├── nixos/            # NixOS system modules
│   └── home-manager/     # Home Manager user modules
├── hosts/                 # Host-specific configurations (tui, weka, etc.)
├── users/                 # User-specific home configurations
├── dots/                  # Dotfiles (mostly stuff that goes in ~/.config, not managed directly with nix, uses mkOutOfStoreSymlink)
├── scripts/              # Utility shell scripts
├── justfile              # Command runner tasks
└── statix.toml           # Nix linter configuration
```

## Build, Lint, and Test Commands

### Primary Commands (via just)

```bash
just                      # List all available commands
just build                # Build configuration without applying to check for nix issues
```

### Refactoring Safely (snapshot tests)

`scripts/snapshot.sh` evaluates every host's derivation hash. Because a `.drv`
path is a hash of every input, identical hashes before and after a change prove
the built result is bit-for-bit identical — no matter how aggressive the
refactor. Everything is *evaluated*, never built, so all 4 hosts (2 NixOS + 2
home-manager) can be checked from any machine in ~30s.

```bash
just snap                 # BEFORE refactoring: record the baseline
# ...refactor...
just snap-check           # AFTER: PASS means zero build output changed
just snap-explain nixosConfigurations/tui   # drill into a reported change
```

On a mismatch it reports the blast radius per host and diffs the closure by
package name, so you can tell "added a package" from "only hashes moved".

Known blind spots (things it deliberately cannot see):
- `dots/` — wired up with `mkOutOfStoreSymlink`, so only the symlink target is
  hashed, not the contents. Changes to the nvim config are invisible here.
- Semantically-neutral changes that are real at the derivation level, most
  notably **reordering a package list** (order is load-bearing for buildEnv
  collision priority). Keep list order stable when refactoring.

## Code Style Guidelines

### Nix Files

#### Module Structure

Standard module pattern (use consistently):

```nix
{ config, lib, pkgs, ... }:
let
  cfg = config.modules.<module-name>;
in
{
  options.modules.<module-name> = {
    enable = lib.mkEnableOption "description";
    # other options...
  };

  config = lib.mkIf cfg.enable {
    # configuration here
  };
}
```

#### Comments
- Use `#` for single-line comments
- Place above code, not inline
- Explain "why" not "what"
- Include external references: `# @see: https://...`

#### Platform Conditionals

```nix
if pkgs.stdenv.hostPlatform.isLinux then linuxPackages else darwinPackages
```

### Shell Scripts

- Use `#!/bin/sh` shebang (POSIX shell)
- Add `set -e` for error handling
- Quote variables: `"$VARIABLE"`
- Prefer long flags for clarity: `--verbose` over `-v`

## Common Patterns

### Adding a New Module

1. Create module file: `modules/nixos/my-feature.nix` or `modules/home-manager/my-feature.nix`
2. Use standard module structure (see above)
3. Import in `flake.nix` modules list
4. Enable with `modules.my-feature.enable = true;`

### Accessing Unstable Packages

```nix
# Available as extraSpecialArgs in flake.nix
{ pkgs, pkgs-unstable, ... }:
{
  home.packages = [
    pkgs-unstable.some-newer-package
  ];
}
```

## Weka Services

Apps on weka (home server) are reached only over Tailscale, as Tailscale
Services listed in `weka.tailscaleServices` (see `hosts/weka/tailscale-services.nix`).
Create the Service in the Tailscale admin console *before* deploying a new one. If it
was deployed first, run `tailscale serve drain svc:<name>` then
`tailscale serve advertise svc:<name>` on weka. New services show up on Homepage
(`hosts/weka/homepage.nix`) automatically.

## Rex Config

Rex (terminal multiplexer, macOS) is configured in two places:
- `dots/rex/init.lua` - keybindings and actions (linked to `~/.config/rex/init.lua`).
  Validate with `rex config check`, apply with `rex config reload`. Rex's Lua API has
  no settings/theme API, and the app warns about bindings to actions it doesn't have.
- `modules/home-manager/rex.nix` - app settings from Rex's Settings window, written to
  the `com.superlogical.rex` user defaults on `just switch`. Custom themes are a data
  blob, kept as `dots/rex/custom-themes.json` and written by an activation step.

To pull settings changed in Rex's UI back into the repo:
1. `just rex-diff` - prints changed/untracked keys as ready-to-paste Nix lines.
2. Copy changed values into `rex.nix`. For untracked keys, ask whether to sync the
   key (add to `rex.nix`) or leave it per-machine (add to `IGNORED` in
   `scripts/rex-settings.sh`).
3. If themes differ, `just rex-export-themes`. If a theme id changed, update
   `Workspace.lightThemeID` in `rex.nix` to match.
4. Re-run `just rex-diff` until it reports a match.

## Neovim Config

Located in `dots/nvim/`

### Plugin Management

**Hybrid System: Nix + lazy.nvim**. Installing lazy via nix saves bootstrapping it. And some plugins have compiled dependencies, which nix deals with better.

- Nix-managed plugins:
  - Installed via `modules/home-manager/devtools.nix`
  - Configured in `lua/config/` (NOT `lua/plugins/`)
  - Loaded in `init.lua` BEFORE lazy.nvim setup
- lazy.nvim-managed: Everything else
  - Automatically discovered from `lua/plugins/*.lua`
  - Versions locked in `lazy-lock.json`

### Directory Structure

```
dots/nvim/
├── init.lua                # Entry point
├── lazy-lock.json          # Plugin versions
├── lua/
│   ├── config/             # Core vim settings (no plugins)
│   └── plugins/            # Plugin specs by category
└── snippets/               # VSCode-format snippets
```

### Keybinding Conventions

**Leader key:** `<Space>` (both leader and localleader)

**Prefix Organization:**
- `<leader>f` - Find/search (telescope)
- `<leader>l` - LSP operations
- `<leader>g` - Git operations
- `<leader>e` - File explorer
- `<leader>d` - Debugging (DAP)
- `<leader>h` - Git hunks
- `,<key>` - Quick actions (`,f` find files, `,a` live grep)
- `\<key>` - Toggles (`\d` diagnostics, `\f` format-on-save)
- `gd`/`gh`/`gI` - LSP go-to operations

**Always include** `desc` parameter for discoverability.

### File Organization Philosophy

- related plugins in same file
- `config/` for vim settings, `plugins/` for plugin specs
- Follow vanilla vim/neovim patterns where practical

### Getting Docs and Debugging

**Test changes headlessly:**
```bash
# Check if config loads without errors
nvim --headless -c 'quit' && echo "OK" || echo "Failed"

# Test specific lua file
nvim --headless -c 'luafile lua/plugins/lsp.lua' -c 'quit'
```

**Find doc files for grepping:**
- `:help` is interactive and will hang if called headlessly, you must search plugin source code for docs
- sometime help docs are not complete, and searching plugin source code is required too
```bash
# Print all runtime paths (includes plugin doc dirs)
nvim --headless -c 'lua print(vim.inspect(vim.api.nvim_list_runtime_paths()))' -c 'quit'

# Print lazy plugin root
nvim --headless -c 'lua print(require("lazy.core.config").options.root)' -c 'quit'

# Then grep doc files
rg "pattern" ~/.local/share/nvim/lazy/*/doc/*.txt
```

**Debug print values:**
```bash
nvim --headless -c 'lua vim.print(vim.fn.stdpath("config"))' -c 'quit'
nvim --headless -c 'lua vim.print(require("lazy.core.config").plugins["telescope.nvim"])' -c 'quit'
```
