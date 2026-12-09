# claude-statusline

Status line pour [Claude Code](https://claude.com/claude-code), sous Windows, Linux et macOS.

```text
main · Opus (high) · Context: 12% · Session: 75% - 2 h 13 min · Week: 3% · Fable: 95% · Caveman: Full
Build images ████████░░░░░░░░░░░░ 42/89 47% restant: 12 min
```

| Élément | Contenu |
| --- | --- |
| `main` | branche git du dossier courant |
| `Opus (high)` | modèle et niveau d'effort |
| `Context` | part de la fenêtre de contexte utilisée |
| `Session` | quota des 5 heures, et durée avant sa remise à zéro |
| `Week` | quota des 7 jours |
| `Fable` | quota hebdomadaire propre au modèle Fable, affiché seulement au-dessus de 0 % |
| `Caveman` | mode du plugin Caveman |
| ligne suivante | une barre par traitement de fond déclaré avec `progress` |

Les pourcentages sont verts, jaunes à partir de 70 %, rouges à partir de 90 %. Un élément sans donnée n'est pas affiché : sans le plugin Caveman, par exemple, son badge n'apparaît pas.

## Prérequis

| | Windows | Linux | macOS |
| --- | --- | --- | --- |
| [Claude Code](https://claude.com/claude-code) | requis | requis | requis |
| `bash` | [Git pour Windows](https://git-scm.com/download/win) : `winget install --id Git.Git` | déjà présent en général | déjà présent (3.2 suffit) |
| [`jq`](https://jqlang.org/) | `winget install jqlang.jq` | `sudo apt install jq`, `sudo dnf install jq`… | `brew install jq` |
| `curl` (quota Fable seulement) | fourni avec Git | déjà présent en général | déjà présent |

Si `jq` est absent, l'installeur propose de l'installer avec le gestionnaire de paquets de votre système.

## Installation

Récupérez le projet, sur tous les systèmes :

```bash
git clone https://github.com/Oumbra/claude-statusline.git
cd claude-statusline
```

**Linux et macOS**

```bash
./install.sh
```

**Windows** (PowerShell)

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

Sous WSL, suivez la procédure Linux : elle installe la status line pour le Claude Code de WSL, pas pour celui de Windows.

| `install.sh` | `install.ps1` | Effet |
| --- | --- | --- |
| `--with-claude-instructions` | `-WithClaudeInstructions` | Claude déclare lui-même ses traitements longs (voir [Barres de progression](#barres-de-progression)) |
| `--yes` | `-Yes` | installe `jq` sans demander |
| `--uninstall` | `-Uninstall` | désinstalle (voir [Désinstallation](#désinstallation)) |

L'installeur copie les fichiers dans `~/.claude` (ou `$CLAUDE_CONFIG_DIR`) et ne modifie que la clé `statusLine` de `settings.json`. La configuration précédente est sauvegardée dans `~/.claude/claude-statusline-backup`.

## Utilisation

Il n'y a rien à lancer : la status line s'affiche en bas de Claude Code et se met à jour toutes les 2 secondes. Si elle n'apparaît pas, relancez Claude Code.

Pour la mettre à jour, lancez `git pull` dans le dossier du projet, puis relancez l'installeur.

## Barres de progression

La commande `progress` déclare un traitement de fond. Sa barre s'affiche dans les sessions Claude Code ouvertes sur le même dossier, et disparaît une fois le total atteint.

Sous Windows, lancez ces commandes dans Git Bash.

```bash
P="$HOME/.claude/progress/bin/progress"
bash "$P" start images 89 --label "Build images" --glob 'out/*.png'
```

L'avancement vient d'un journal (`--log`, avec ou sans `--pattern`), de fichiers produits (`--glob`) ou d'appels à `progress tick`. Lancez `bash "$P"` sans argument pour l'aide complète.

Avec `--with-claude-instructions`, l'installeur copie [`PROGRESS.md`](src/PROGRESS.md) dans `~/.claude` et l'importe dans votre `CLAUDE.md` global : Claude déclare alors ses traitements longs sans qu'on le lui demande. Cette option ajoute ces instructions au contexte de toutes vos sessions.

## Désinstallation

Depuis le dossier du projet :

**Linux et macOS**

```bash
./install.sh --uninstall
```

**Windows** (PowerShell)

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
```

La status line précédente est restaurée s'il y en avait une. Les fichiers installés, les barres de progression en cours et l'import `@PROGRESS.md` sont supprimés ; vos autres réglages sont conservés. `jq` reste installé.

## Accès réseau et identifiants

Claude Code ne transmet pas le quota Fable à la status line. Le script lit donc votre jeton OAuth Claude Code (`~/.claude/.credentials.json`, ou le trousseau sous macOS) et interroge `https://api.anthropic.com/api/oauth/usage` au plus une fois par minute. Le jeton n'est envoyé qu'à Anthropic. Cette API n'est pas documentée et peut changer ; dans ce cas, seul l'élément `Fable` disparaît.

## Tests

```bash
bash tests/test.sh
```

Les tests travaillent dans un dossier temporaire, sans toucher à `~/.claude`. GitHub Actions les lance sous Linux, macOS (bash 3.2) et Windows.

## Licence

[MIT](LICENSE)
