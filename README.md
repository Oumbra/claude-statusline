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

## Installation

Prérequis : `bash` et [`jq`](https://jqlang.org/). L'installeur propose d'installer `jq` s'il est absent. `curl` sert seulement au quota Fable.

Récupérez le projet :

```bash
git clone https://github.com/Oumbra/claude-statusline.git
cd claude-statusline
```

**Linux et macOS**

```bash
./install.sh
```

**Windows** ([Git pour Windows](https://git-scm.com/download/win) est requis)

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

| `install.sh` | `install.ps1` | Effet |
| --- | --- | --- |
| `--with-claude-instructions` | `-WithClaudeInstructions` | Claude déclare lui-même ses traitements longs (voir ci-dessous) |
| `--yes` | `-Yes` | installe `jq` sans demander |
| `--uninstall` | `-Uninstall` | désinstalle et restaure la configuration précédente |

L'installeur copie les fichiers dans `~/.claude` (ou `$CLAUDE_CONFIG_DIR`) et ne modifie que la clé `statusLine` de `settings.json`. La configuration précédente est sauvegardée dans `~/.claude/claude-statusline-backup`. Pour mettre à jour : `git pull`, puis relancez l'installeur.

## Barres de progression

La commande `progress` déclare un traitement de fond. Sa barre s'affiche dans les sessions Claude Code ouvertes sur le même dossier, et disparaît une fois le total atteint.

```bash
P="$HOME/.claude/progress/bin/progress"
bash "$P" start images 89 --label "Build images" --glob 'out/*.png'
```

L'avancement vient d'un journal (`--log`, avec ou sans `--pattern`), de fichiers produits (`--glob`) ou d'appels à `progress tick`. Lancez `bash "$P"` sans argument pour l'aide complète.

Avec `--with-claude-instructions`, l'installeur copie [`PROGRESS.md`](src/PROGRESS.md) dans `~/.claude` et l'importe dans votre `CLAUDE.md` global : Claude déclare alors ses traitements longs sans qu'on le lui demande. Cette option ajoute ces instructions au contexte de toutes vos sessions.

## Accès réseau et identifiants

Claude Code ne transmet pas le quota Fable à la status line. Le script lit donc votre jeton OAuth Claude Code (`~/.claude/.credentials.json`, ou le trousseau sous macOS) et interroge `https://api.anthropic.com/api/oauth/usage` au plus une fois par minute. Le jeton n'est envoyé qu'à Anthropic. Cette API n'est pas documentée et peut changer ; dans ce cas, seul l'élément `Fable` disparaît.

## Tests

```bash
bash tests/test.sh
```

Les tests travaillent dans un dossier temporaire, sans toucher à `~/.claude`. GitHub Actions les lance sous Linux, macOS (bash 3.2) et Windows.

## Licence

[MIT](LICENSE)
