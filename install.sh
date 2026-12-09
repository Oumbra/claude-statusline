#!/bin/bash
# Installe la status line de Claude Code sous Linux et macOS.
# Sous Windows, préférer install.ps1 : il ne demande ni Git Bash ni jq.
#
#   ./install.sh [options]
#     --with-claude-instructions  demande aussi à Claude de déclarer ses traitements longs
#                                 (ajoute PROGRESS.md et une ligne « @PROGRESS.md » à CLAUDE.md)
#     --yes                       installe jq sans demander s'il est absent
#     --uninstall                 désinstalle et restaure la configuration précédente
#     --help                      affiche cette aide
#
# Dossier cible : $CLAUDE_CONFIG_DIR, sinon ~/.claude.
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/src"
CFG="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
if command -v cygpath >/dev/null 2>&1; then CFG=$(cygpath -u "$CFG"); fi
SETTINGS="$CFG/settings.json"
CLAUDE_MD="$CFG/CLAUDE.md"
BACKUP="$CFG/claude-statusline-backup"  # état d'avant la première installation

say() { printf '%s\n' "$*"; }
die() { printf 'Erreur : %s\n' "$*" >&2; exit 1; }
usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; }

instructions=0 assume_yes=0 uninstall=0
for arg in "$@"; do
  case "$arg" in
    --with-claude-instructions) instructions=1 ;;
    --yes|-y) assume_yes=1 ;;
    --uninstall) uninstall=1 ;;
    --help|-h) usage; exit 0 ;;
    *) usage >&2; die "option inconnue : $arg" ;;
  esac
done

# Commande d'installation de jq pour le gestionnaire de paquets présent (vide si aucun).
jq_install_command() {
  local sudo=""
  [ "$(id -u)" = 0 ] || sudo="sudo "
  if   command -v brew    >/dev/null 2>&1; then echo "brew install jq"
  elif command -v apt-get >/dev/null 2>&1; then echo "${sudo}apt-get install -y jq"
  elif command -v dnf     >/dev/null 2>&1; then echo "${sudo}dnf install -y jq"
  elif command -v apk     >/dev/null 2>&1; then echo "${sudo}apk add jq"
  elif command -v zypper  >/dev/null 2>&1; then echo "${sudo}zypper install -y jq"
  elif command -v winget  >/dev/null 2>&1; then
    echo "winget install --exact --id jqlang.jq --accept-source-agreements --accept-package-agreements"
  elif command -v scoop   >/dev/null 2>&1; then echo "scoop install jq"
  elif command -v pacman  >/dev/null 2>&1; then echo "${sudo}pacman -S --noconfirm jq"
  fi
}

ensure_jq() {
  command -v jq >/dev/null 2>&1 && return
  local cmd answer=""
  cmd=$(jq_install_command)
  [ -n "$cmd" ] || die "jq est requis. Installez-le (https://jqlang.org/download/) puis relancez."
  if [ "$assume_yes" = 0 ]; then
    [ -t 0 ] || die "jq est requis. Lancez « $cmd » ou relancez avec --yes."
    read -r -p "jq est requis. Lancer « $cmd » ? [o/N] " answer
    case "$answer" in [oOyY]*) ;; *) die "jq est requis." ;; esac
  fi
  $cmd
  # winget ne met à jour le PATH que des nouveaux terminaux.
  if [ -n "${LOCALAPPDATA:-}" ] && command -v cygpath >/dev/null 2>&1; then
    PATH="$PATH:$(cygpath -u "$LOCALAPPDATA")/Microsoft/WinGet/Links"
  fi
  command -v jq >/dev/null 2>&1 || die "jq est installé mais introuvable. Ouvrez un nouveau terminal et relancez."
}

check_settings() {  # refuse de toucher à un settings.json illisible
  [ -s "$SETTINGS" ] || return 0
  jq -e 'type == "object"' "$SETTINGS" >/dev/null 2>&1 \
    || die "$SETTINGS n'est pas un JSON valide. Rien n'a été modifié."
}

# write_settings <filtre jq> [arguments jq] : réécrit settings.json en gardant tout le reste.
# « cat > » et non « mv » : un settings.json qui est un lien symbolique le reste.
write_settings() {
  local new
  [ -s "$SETTINGS" ] || echo '{}' > "$SETTINGS"
  new=$(jq "$@" < "$SETTINGS") || die "échec de la mise à jour de $SETTINGS"
  printf '%s\n' "$new" | tr -d '\r' > "$SETTINGS"
}

do_install() {
  local target command
  mkdir -p "$CFG"
  check_settings

  if [ ! -d "$BACKUP" ]; then
    mkdir -p "$BACKUP"
    if [ -f "$CFG/statusline.sh" ]; then cp -p "$CFG/statusline.sh" "$BACKUP/statusline.sh"; fi
    if [ -f "$CFG/progress/bin/progress" ]; then cp -p "$CFG/progress/bin/progress" "$BACKUP/progress"; fi
    if [ -s "$SETTINGS" ]; then
      cp -p "$SETTINGS" "$BACKUP/settings.json"
      jq '.statusLine' "$SETTINGS" > "$BACKUP/statusLine.json"
    fi
    say "Configuration précédente sauvegardée dans $BACKUP"
  fi

  mkdir -p "$CFG/progress/bin" "$CFG/progress/jobs"
  cp "$SRC/statusline.sh" "$CFG/statusline.sh"
  cp "$SRC/progress" "$CFG/progress/bin/progress"
  chmod +x "$CFG/statusline.sh" "$CFG/progress/bin/progress"

  target="$CFG/statusline.sh"
  if command -v cygpath >/dev/null 2>&1; then target=$(cygpath -m "$target"); fi
  command="bash \"$target\""
  write_settings --arg command "$command" \
    '.statusLine = {type: "command", command: $command, refreshInterval: 2}'

  if [ "$instructions" = 1 ]; then
    if [ -f "$CFG/PROGRESS.md" ] && ! cmp -s "$SRC/PROGRESS.md" "$CFG/PROGRESS.md"; then
      cp -p "$CFG/PROGRESS.md" "$BACKUP/PROGRESS.md"
    fi
    cp "$SRC/PROGRESS.md" "$CFG/PROGRESS.md"
    if ! grep -q '^@PROGRESS\.md' "$CLAUDE_MD" 2>/dev/null; then
      # Dernière ligne sans retour à la ligne : en ajouter un avant.
      if [ -s "$CLAUDE_MD" ] && [ -n "$(tail -c 1 "$CLAUDE_MD")" ]; then echo >> "$CLAUDE_MD"; fi
      echo '@PROGRESS.md' >> "$CLAUDE_MD"
    fi
    say "Instructions « progress » ajoutées à $CLAUDE_MD"
  fi

  say "Status line installée dans $CFG"
  say "Relancez Claude Code si elle n'apparaît pas."
}

do_uninstall() {
  check_settings
  if [ -s "$SETTINGS" ] && jq -e '.statusLine.command // "" | test("/statusline\\.(sh|ps1)\"$")' "$SETTINGS" >/dev/null; then
    if [ -s "$BACKUP/statusLine.json" ]; then
      write_settings --argjson previous "$(cat "$BACKUP/statusLine.json")" \
        'if $previous == null then del(.statusLine) else .statusLine = $previous end'
    else
      write_settings 'del(.statusLine)'
    fi
  fi

  rm -f "$CFG/statusline.sh" "$CFG/progress/bin/progress"
  if [ -f "$BACKUP/statusline.sh" ]; then cp -p "$BACKUP/statusline.sh" "$CFG/statusline.sh"; fi
  if [ -f "$BACKUP/progress" ]; then cp -p "$BACKUP/progress" "$CFG/progress/bin/progress"; fi
  rm -f "$CFG/progress/jobs/"*.job "$CFG/progress/jobs/"*.hist
  rmdir "$CFG/progress/bin" "$CFG/progress/jobs" "$CFG/progress" 2>/dev/null || true

  if grep -q '^@PROGRESS\.md' "$CLAUDE_MD" 2>/dev/null; then
    local rest
    rest=$(grep -v '^@PROGRESS\.md' "$CLAUDE_MD" || true)
    if [ -n "$rest" ]; then printf '%s\n' "$rest" > "$CLAUDE_MD"; else : > "$CLAUDE_MD"; fi
    rm -f "$CFG/PROGRESS.md"
    if [ -f "$BACKUP/PROGRESS.md" ]; then cp -p "$BACKUP/PROGRESS.md" "$CFG/PROGRESS.md"; fi
  fi

  rm -f "$BACKUP/statusline.sh" "$BACKUP/statusLine.json" "$BACKUP/settings.json" "$BACKUP/progress" "$BACKUP/PROGRESS.md"
  rmdir "$BACKUP" 2>/dev/null || true
  say "Status line désinstallée de $CFG"
}

ensure_jq
if [ "$uninstall" = 1 ]; then do_uninstall; else do_install; fi
