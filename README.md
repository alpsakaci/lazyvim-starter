# LazyVim IDE: Python, Go, PHP, Flutter, JS/TS + multi-repo workspace

A personal Neovim configuration built on [LazyVim](https://github.com/LazyVim/LazyVim) that turns the terminal into a full IDE for working on **several related repos at once** (for example a backend, a mobile app and an admin panel kept side by side in one folder) together with an AI agent (Claude Code).

## What it is for

Most projects I work on are a folder of sibling repos:

```
~/projects/myapp/
├── myapp/            # Go or Python backend
├── myapp_mobile/     # Flutter app
└── myapp_admin/      # JS/TS frontend
```

Opening Neovim in the parent folder (`cd ~/projects/myapp && nvim`) gives one workspace for all of them:

- **Git across all repos:** lazygit for any repo, plus one picker that lists the changes in every repo, with stage / restore / fetch / pull.
- **Debugging across all repos:** every project's `.vscode/launch.json` is read, so the same configs as VS Code work here; several debug sessions (e.g. backend + app) can run at once.
- **Tasks across all repos:** `make` targets, `go run/test`, `flutter run/test/analyze` from every project in one list.
- **Languages:** Python, Go, PHP, Dart/Flutter and JavaScript/TypeScript, each with LSP, linting, formatting, debugging and tests.
- **AI agent next to the code:** Claude Code runs in a terminal on the right, always the same session, visible from the git and code screens.

## How it works

On startup (`nvim` or `nvim <folder>`) the workspace builds four **screens** (tabs). Pick a screen by clicking its name on the top bar, with `Option-1..4`, or with `<leader>1..4`.

| Screen | Layout | Use it for |
|---|---|---|
| **1 Git** | lazygit · claude | Reviewing and committing changes, asking claude about them |
| **2 Code** | explorer · code · claude | Writing code with claude beside you |
| **3 Debug** | explorer · code · dap-ui (scopes, watches, stacks, breakpoints, REPL) | Debugging with `F5` from `launch.json` |
| **4 Term** | explorer · code · shell in the start folder | Running commands; the shell restarts if you exit it |

The explorer and code window stay in the same place in screens 2–4, and the right-hand column has the same width on every screen, so switching screens does not move anything you are reading.

A typical session:

1. `cd ~/projects/myapp && nvim` — screen 1 opens with lazygit and claude.
2. Ask claude for a change, or switch to screen 2 (`Option-2`) and edit; open files from lazygit with `e`.
3. `<leader>rr` to run a task (e.g. `make dev`, `flutter run`) in a bottom terminal; `<leader>rl` restarts it.
4. `Option-3`, set breakpoints with `<leader>db`, start with `F5`; pick a config from any project's `launch.json`. `<leader>dn` starts a second session in parallel.
5. `<leader>gW` to see every repo's changes, then back to screen 1 to commit.

Opening Neovim with a file (`nvim foo.go`), from inside another Neovim terminal, or with `vim.g.workspace_autostart = false` skips the workspace and gives plain LazyVim.

---

## Installation

### 1. Install the system tools

**macOS (Homebrew)**

```bash
xcode-select --install                       # C compiler for treesitter parsers
brew install neovim git ripgrep fd lazygit curl
brew install --cask font-jetbrains-mono-nerd-font

# Only the languages you use:
brew install node                            # JS/TS, and needed by pyright, intelephense, php-debug-adapter
brew install python                          # Python
brew install go                              # Go
brew install php composer                    # PHP
brew install --cask flutter                  # Dart/Flutter (plus Xcode / Android Studio for devices)
pecl install xdebug                          # PHP debugging (see "Installing Xdebug" under PHP below)

# AI agent in the right-hand terminal (optional):
npm install -g @anthropic-ai/claude-code
```

**Linux (Debian/Ubuntu)**

```bash
sudo apt install git build-essential curl unzip tar gzip ripgrep fd-find
# Neovim ≥ 0.11: the apt package is usually too old; use the release tarball or AppImage
#   https://github.com/neovim/neovim/releases
# lazygit: https://github.com/jesseduffield/lazygit#installation
# Node, Python 3 (+ python3-venv), Go, PHP + Composer, Flutter: as needed
# Nerd Font: download from https://www.nerdfonts.com and select it in your terminal
```

Check the versions: `nvim --version` (≥ 0.11), `git --version` (≥ 2.19).

### 2. Set up the terminal

- Select the **Nerd Font** in your terminal's profile, otherwise icons show as boxes.
- Use a **true-color** terminal (Ghostty, kitty, WezTerm, iTerm2; Terminal.app also works).
- **Option key:** the screen shortcuts work either way. With Option as a normal key (macOS default) it sends `¡ ™ £ ¢`, which are mapped; with Option as Meta/Alt (Ghostty, kitty, WezTerm) it sends `<M-1>..<M-4>`, also mapped. iTerm2's "Esc+" setting does not reach terminal mode, so leave Option as "Normal" there.

### 3. Back up any existing Neovim config

```bash
mv ~/.config/nvim{,.bak}
mv ~/.local/share/nvim{,.bak}
mv ~/.local/state/nvim{,.bak}
mv ~/.cache/nvim{,.bak}
```

Skip the lines for folders that do not exist.

### 4. Clone and link the config

```bash
git clone https://github.com/alpsakaci/lazyvim-starter.git ~/projects-alpsakaci/lazyvim-starter
ln -s ~/projects-alpsakaci/lazyvim-starter ~/.config/nvim
```

`~/.config/nvim` is a symlink, so edit the files in the repo and commit from there. (Cloning straight into `~/.config/nvim` also works.)

### 5. First launch

```bash
nvim
```

- lazy.nvim installs itself and every plugin at the versions in `lazy-lock.json`. Wait until it finishes, then quit and reopen Neovim.
- Mason installs the LSP servers, linters, formatters and debuggers in the background. Watch progress with `:Mason`; a tool whose system dependency is missing (e.g. `gopls` without Go) shows as failed.
- Treesitter parsers compile the first time a file of that language is opened.

### 6. Check the installation

```vim
:checkhealth   " missing dependencies (look at lazy, mason, snacks, nvim-treesitter)
:Mason         " LSP / formatter / debugger install status
:Lazy          " plugin status
:LspInfo       " in a source file: is the language server attached?
```

Then open a project folder (`cd <folder> && nvim`) and check that the four screens appear on the top bar.

### 7. Per-project setup

- **Debugging:** add `.vscode/launch.json` to each project (the same file VS Code uses). When Neovim is opened in the parent folder, `F5` lists the configs of every subproject (the current file's project first, each name prefixed with `[project]`).
- **Python:** create a virtualenv in the project and pick it with `<leader>cv`; install `pytest` there for tests.
- **PHP:** install PHPUnit/Pest in the project for tests, enable Xdebug for debugging.
- **Flutter:** `flutter doctor` should pass; `config/*.json` files are offered as `--dart-define-from-file` when running.

### Updating

```bash
cd ~/projects-alpsakaci/lazyvim-starter && git pull
```

Then in Neovim: `:Lazy restore` (plugins to the versions in `lazy-lock.json`) and `:MasonUpdate`. `:Lazy update` moves plugins to their latest versions and changes `lazy-lock.json`; commit it if everything works.

### Uninstalling

```bash
rm ~/.config/nvim                          # the symlink only
rm -rf ~/.local/share/nvim ~/.local/state/nvim ~/.cache/nvim
```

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

#### JavaScript / TypeScript

| Component | Tool | Source |
|---|---|---|
| LSP | `vtsls` | Mason (needs Node) |
| Debug | `js-debug-adapter` (`pwa-node`; `node-terminal` configs such as `"command": "yarn dev"` also work) | Mason (needs Node) |
| **System** | **Node.js** (+ yarn/pnpm if the project uses them) | |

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

## Settings (`lua/config/options.lua`)

```lua
vim.g.workspace_autostart = false        -- don't build the four-screen workspace on startup
vim.g.workspace_agent_cmd = false        -- don't start claude in the terminal (or e.g. "claude --continue")
vim.g.workspace_terminal_width = 80      -- right-hand column width on every screen (default: 40% of the screen)
vim.g.workspace_code_explorer = false    -- don't open the explorer in screens 2–4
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

> If Option is not set to act as Meta (the macOS default), the characters `¡` `™` `£` `¢` do the same. iTerm2's "Esc+" setting does not work in terminal mode.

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
