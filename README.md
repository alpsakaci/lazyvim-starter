# LazyVim IDE: Python, Go, PHP, Flutter + multi-repo workspace

A personal Neovim configuration built on [LazyVim](https://github.com/LazyVim/LazyVim). It includes:

- **Languages:** Python, Go, PHP and Dart/Flutter, each with LSP, linting, formatting, debugging and tests.
- **Debugging:** reads `.vscode/launch.json`, including the configs of projects in subfolders, and can run several debug sessions at once.
- **Workspace:** four screens (tabs), picked from the bar on the top line (click) or with `Option-1..4`. Screen 1: lazygit + claude. Screen 2: file explorer + code + the same claude terminal. Screen 3: file explorer + code + dap-ui. Screen 4: file explorer + code + a shell in the start folder. The explorer and the code window stay in the same place in screens 2–4.
- **Task runner:** builds a task list from `Makefile`, `go.mod` and `pubspec.yaml`.
- **Multi-repo git:** shows the changes in every repo of the workspace in one picker.

---

## Dependencies

The tools Mason installs need some system tools of their own. For example, `pyright` needs Node and `debugpy` needs Python. The tables below list what each feature needs.

### 1. Required (for everything)

| Tool | Version | Used for |
|---|---|---|
| **Neovim** | ≥ 0.11 (0.12 recommended) | — |
| **git** | ≥ 2.19 | Plugin installation (lazy.nvim) and the workspace git features |
| **C compiler** (`clang`/`gcc`) | — | Compiling treesitter parsers (`xcode-select --install`) |
| **tree-sitter CLI** | ≥ 0.25 | Installing parsers with `nvim-treesitter` (main branch). Mason installs it automatically (`tree-sitter-cli`) |
| **curl**, **tar**, **unzip**, **gzip** | — | Downloading and unpacking Mason packages |
| **ripgrep** (`rg`) | — | File search and grep. The pickers are configured to use `rg` |
| **Nerd Font** | — | Icons. Your terminal must use a Nerd Font (e.g. `font-jetbrains-mono-nerd-font`) |
| True-color terminal | — | Ghostty, kitty, WezTerm, iTerm2, etc. |

### 2. Workspace layout (`lua/workspace/*`)

| Tool | Used for | If it is missing |
|---|---|---|
| **lazygit** | Left pane of screen 1, `<leader>gg`, `<leader>al`, and `Alt-g` in the changes picker | The left pane of screen 1 stays empty |
| **claude** (Claude Code CLI) | Starts in the right-hand terminal of screens 1 and 2 | The terminal opens a plain shell. To turn it off: `vim.g.workspace_agent_cmd = false` |
| `sed`, POSIX `sh` | Opening files from lazygit (`e`) in screen 2, through an editor script | Already present on macOS and Linux |

### 3. Language support

Mason installs its tools automatically on first launch; watch progress with `:Mason`. You must install the tools in the **System** rows yourself.

#### Python

| Component | Tool | Source |
|---|---|---|
| LSP | `pyright` | Mason (needs Node) |
| Lint and LSP | `ruff` | Mason |
| Format | `isort` + `black` | Mason |
| Debug | `debugpy` (`nvim-dap-python`) | Mason (needs Python 3) |
| Tests | `neotest-python` (pytest) | `pytest` must be installed in the project |
| Virtualenv picker | `venv-selector.nvim` (`<leader>cv`) | — |
| **System** | **Python 3** (with the `venv` module), **Node.js + npm** | |

#### Go

| Component | Tool | Source |
|---|---|---|
| LSP | `gopls` | Mason (needs Go) |
| Lint | `golangci-lint` | Mason |
| Format | `gofumpt` + `goimports` | Mason |
| Debug | `delve` (`nvim-dap-go`, 120 s start timeout) | Mason |
| Tests | `neotest-golang` | — |
| **System** | **Go** (≥ 1.21) | |

#### PHP

| Component | Tool | Source |
|---|---|---|
| LSP | `phpactor` (LazyVim default) | Mason (needs PHP + Composer) |
| LSP (alternative) | `intelephense` | Mason (needs Node). To use it, add `vim.g.lazyvim_php_lsp = "intelephense"` to `options.lua` |
| Lint | `phpcs` | Mason |
| Format | `php-cs-fixer` | Mason |
| Debug | `php-debug-adapter` (Xdebug, ports 9003 and 9000) | Mason. The adapter runs with **`node`** |
| Tests | `neotest-phpunit`, `neotest-pest` | PHPUnit/Pest must be installed in the project |
| **System** | **PHP**, **Composer**, **Node.js**, **Xdebug** (for debugging) | |

Installing Xdebug (macOS, Homebrew PHP):

```bash
pecl install xdebug
```

Then add this to `php.ini` (or `conf.d/ext-xdebug.ini`):

```ini
zend_extension="xdebug.so"
xdebug.mode=debug
xdebug.start_with_request=yes
xdebug.client_port=9003
```

`php -v` should now print "with Xdebug".

#### Dart / Flutter

| Component | Tool | Source |
|---|---|---|
| LSP | `dartls` | The Dart SDK itself (not Mason) |
| Debug | `flutter debug_adapter` | Flutter SDK. Asks for a device via `flutter devices`; hot reloads on save |
| Tests | `neotest-dart` | — |
| Tasks | `flutter run/test/analyze/pub get` | Flutter SDK |
| **System** | **Flutter SDK** (`flutter` and `dart` on `PATH`), plus Xcode and/or Android Studio for devices and emulators | |

#### Lua and shell

| Component | Tool | Source |
|---|---|---|
| LSP | `lua-language-server` | Mason |
| Format | `stylua`, `shfmt` | Mason |

### 4. Task runner (`lua/runner.lua`)

| Project file | Tool needed |
|---|---|
| `Makefile` | `make` |
| `go.mod` | `go` |
| `pubspec.yaml` | `flutter` |

### 5. Optional

| Tool | Used for |
|---|---|
| `fd` | Faster file listing in some LazyVim pickers |
| `fzf` | Only if you switch the picker to `fzf-lua` (default: Snacks picker) |

---

## Quick install (macOS)

```bash
# System tools
xcode-select --install
brew install neovim git ripgrep fd lazygit node python go php composer
brew install --cask font-jetbrains-mono-nerd-font
brew install --cask flutter                 # for Dart/Flutter
npm install -g @anthropic-ai/claude-code    # for the right-hand terminal
pecl install xdebug                         # for PHP debugging (see the ini settings above)

# Configuration
git clone https://github.com/alpsakaci/lazyvim-starter.git ~/projects-alpsakaci/lazyvim-starter
ln -s ~/projects-alpsakaci/lazyvim-starter ~/.config/nvim

nvim   # plugins install from lazy-lock.json; tools install through Mason
```

After installing, check from inside Neovim:

```vim
:checkhealth   " missing dependencies
:Mason         " LSP/formatter/debugger install status
:Lazy          " plugins
```

> `~/.config/nvim` is a symlink to this repo, so make changes in the repo directly. `:Lazy update` changes `lazy-lock.json`; remember to commit it.

---

## Settings (`lua/config/options.lua`)

```lua
vim.g.workspace_autostart = false        -- don't build the two-tab layout on startup
vim.g.workspace_agent_cmd = false        -- don't start claude in the terminal (or e.g. "claude --continue")
vim.g.workspace_terminal_width = 80      -- claude terminal width in screens 1 and 2 (default: 40% of the screen)
vim.g.workspace_code_explorer = false    -- don't open the explorer in screens 2 and 3
vim.g.lazyvim_php_lsp = "intelephense"   -- PHP LSP: intelephense instead of phpactor
```

---

## Keybindings

### Workspace

| Key | Action |
|---|---|
| Click on the top bar / `Option-1` / `<leader>1` | Screen 1: lazygit + claude |
| Click on the top bar / `Option-2` / `<leader>2` | Screen 2: explorer + code + claude |
| Click on the top bar / `Option-3` / `<leader>3` | Screen 3: explorer + code + debug (dap-ui on the right, same width as claude in screen 2) |
| Click on the top bar / `Option-4` / `<leader>4` | Screen 4: explorer + code + shell in the start folder (`<C-h>` / `<C-l>` move between windows from the shell too) |
| `<leader>aa` | Focus the terminal (claude) |
| `<leader>al` | Focus lazygit |
| `<C-h>` in the terminal | Move left |
| `<C-\><C-n>` in the terminal | Switch to normal mode |
| `<C-l>` in lazygit | Move to the terminal |
| `Option-K` (`˚`) | Redraw the screen, in every mode (e.g. after Terminal.app's Cmd+K wipes it) |

> If Option is not set to act as Meta (the macOS default), the characters `¡` / `™` do the same. iTerm2's "Esc+" setting does not work in terminal mode.

### Git (all repos)

| Key | Action |
|---|---|
| `<leader>gg` | lazygit in the current file's repo (repo picker if none) |
| `<leader>gw` | Workspace repos (`Enter` switch lazygit, `Alt-f` fetch, `Alt-p` pull, `Alt-c` changes) |
| `<leader>gW` | Changes in all repos (`Tab` stage, `Ctrl-r` restore, `Alt-g` lazygit) |
| `<C-r>` in lazygit | Workspace repos picker; the chosen repo opens in lazygit (replaces lazygit's "recent repos") |

### Task runner

| Key | Action |
|---|---|
| `<leader>rr` | Run a task (all projects) |
| `<leader>rp` | Run a task (current project) |
| `<leader>rl` | Restart the last task |
| `<leader>rt` | Toggle the last task's terminal |

### Debugging (DAP)

| Key | Action |
|---|---|
| `<F5>` | Start / continue (`.vscode/launch.json`) |
| `<F10>` / `<F11>` / `<F12>` | Step over / into / out |
| `<leader>db` | Toggle breakpoint |
| `<leader>dB` | Conditional breakpoint |
| `<leader>du` | Toggle dap-ui |
| `<leader>dn` | New parallel session |
| `<leader>ds` | Switch session |
| `<leader>dT` | Terminate all sessions |
| `<leader>dh` / `<leader>dH` | Flutter hot reload / hot restart |
| `<leader>dPt` / `<leader>dPc` | Python: debug method / class |

`launch.json` notes:

- `${workspaceFolder}` expands to each config's own project root.
- `envFile` is supported.
- Program output from Go (`outputMode=remote`) and Python (`console=internalConsole`) appears in the dap-ui REPL panel.
- If a Flutter config has no `deviceId`, you are asked to pick a device.

### Explorer, search, tabs

| Key | Action |
|---|---|
| `<leader>e` / `<leader>E` | Snacks explorer (root / cwd); hidden files shown |
| `<leader>ff` | Find files (hidden files included) |
| `<leader>sg` | Grep (hidden files included) |
| `<leader>x` / `<leader>tc` / `:tc` / `:tabclose` | Close the tab or buffer (splits stay intact). In the workspace screens only the buffer closes; if the code window itself is closed, it reopens on its own |
| `<leader>uh` | Toggle inlay hints (off by default in Go) |
