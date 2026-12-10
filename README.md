# claude-statusline

A status line for [Claude Code](https://claude.com/claude-code) on Windows, Linux and macOS.

![Status line preview](assets/preview.svg)

| Item | Content |
| --- | --- |
| `main` | git branch of the current folder |
| `Opus (high)` | model and effort level |
| `Context` | share of the context window in use |
| `Session` | 5-hour quota, and time left before it resets |
| `Week` | 7-day quota |
| `Fable` | weekly quota specific to the Fable model, shown only from 1% |
| `Caveman` | mode of the Caveman plugin |
| next line | one bar per background job declared with `progress` |

Percentages are green, then yellow from 70% and red from 90%. Colors are fixed RGB values, so they look the same whatever your terminal theme. The macOS Terminal app falls back to the closest 256-color shades unless it reports truecolor support. Items without data are hidden: without the Caveman plugin, for example, its badge does not appear.

The status line is in English. The installer messages and the `progress` command help are in French.

## Requirements

| | Windows | Linux | macOS |
| --- | --- | --- | --- |
| [Claude Code](https://claude.com/claude-code) | required | required | required |
| Shell | Windows PowerShell 5.1, built into Windows 10 and 11 | `bash`, usually preinstalled | `bash`, preinstalled (3.2 is enough) |
| [`jq`](https://jqlang.org/) | not needed | `sudo apt install jq`, `sudo dnf install jq`… | `brew install jq` |
| `curl` (Fable quota only) | not needed | usually preinstalled | preinstalled |

On Linux and macOS, the installer offers to install `jq` with your package manager if it is missing.

## Installation

Get the project with git:

```bash
git clone https://github.com/Oumbra/claude-statusline.git
cd claude-statusline
```

Without git, [download the ZIP](https://github.com/Oumbra/claude-statusline/archive/refs/heads/main.zip), extract it and open a terminal in the extracted folder.

**Linux and macOS**

```bash
./install.sh
```

**Windows** (PowerShell)

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

Under WSL, follow the Linux steps: they install the status line for Claude Code in WSL, not for Claude Code on Windows.

| `install.sh` | `install.ps1` | Effect |
| --- | --- | --- |
| `--with-claude-instructions` | `-WithClaudeInstructions` | Claude declares its own long-running jobs (see [Progress bars](#progress-bars)) |
| `--yes` | – | installs `jq` without asking |
| `--uninstall` | `-Uninstall` | uninstalls (see [Uninstalling](#uninstalling)) |

The installer copies its files to `~/.claude` (or `$CLAUDE_CONFIG_DIR`) and changes only the `statusLine` key in `settings.json`. Your previous configuration is saved in `~/.claude/claude-statusline-backup`.

## Usage

There is nothing to run: the status line appears at the bottom of Claude Code and refreshes every 2 seconds. If it does not appear, restart Claude Code.

To update it, run `git pull` in the project folder (or download the ZIP again), then run the installer again.

## Progress bars

The `progress` command declares a background job. Its bar appears in the Claude Code sessions opened in the same folder, and disappears once the total is reached.

**Linux and macOS**

```bash
P="$HOME/.claude/progress/bin/progress"
bash "$P" start images 89 --label "Build images" --glob 'out/*.png'
```

**Windows** (PowerShell)

```powershell
$P = "$HOME/.claude/progress/bin/progress.ps1"
powershell -ExecutionPolicy Bypass -File $P start images 89 --label "Build images" --glob 'out/*.png'
```

Progress is read from a log file (`--log`, with or without `--pattern`), from the files produced (`--glob`), or from calls to `progress tick`. Run the command without arguments for the full help, in French.

With the `--with-claude-instructions` option (`-WithClaudeInstructions` on Windows), the installer copies a `PROGRESS.md` file to `~/.claude` and imports it in your global `CLAUDE.md`, so that Claude declares its long-running jobs without being asked. This adds [these instructions](src/PROGRESS.md), written in French, to the context of all your sessions.

## Uninstalling

From the project folder:

**Linux and macOS**

```bash
./install.sh --uninstall
```

**Windows** (PowerShell)

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
```

Your previous status line is restored if you had one. The installed files, the current progress bars and the `@PROGRESS.md` import are removed. Your other settings are kept, and so is `jq`.

## Network access and credentials

Claude Code does not pass the Fable quota to the status line. The script therefore reads your Claude Code OAuth token (`~/.claude/.credentials.json`, or the keychain on macOS) and queries `https://api.anthropic.com/api/oauth/usage` at most once a minute. The token is sent only to Anthropic. This API is undocumented and may change; if it does, only the `Fable` item disappears.

## Tests

```bash
bash tests/test.sh
```

```powershell
powershell -ExecutionPolicy Bypass -File tests/test.ps1
```

The tests run in a temporary folder and do not touch `~/.claude`. GitHub Actions runs them on Linux, macOS (bash 3.2) and Windows.

## License

[MIT](LICENSE)
