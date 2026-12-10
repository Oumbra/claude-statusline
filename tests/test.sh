#!/bin/bash
# Tests de l'installation et du rendu, dans un dossier temporaire. Aucun appel réseau :
# sans identifiants, l'API d'usage n'est pas interrogée (sauf macOS, trousseau vide en CI).
# BASH_BIN : bash à tester (ex. un bash 3.2).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASH_BIN="${BASH_BIN:-bash}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export CLAUDE_CONFIG_DIR="$TMP/config dir"
CFG="$CLAUDE_CONFIG_DIR"
fails=0

ok() {  # ok <nom> <obtenu> <attendu>
  if [ "$2" = "$3" ]; then echo "ok   $1"
  else echo "FAIL $1"; printf '  attendu : %s\n  obtenu  : %s\n' "$3" "$2"; fails=$((fails + 1)); fi
}
plain() { sed $'s/\033\\[[0-9;]*m//g'; }
setting() { jq -r "$1" < "$CFG/settings.json" | tr -d '\r'; }
install() { "$BASH_BIN" "$ROOT/install.sh" "$@" >/dev/null; }

# --- Installation sur une configuration existante
mkdir -p "$CFG"
echo '{"model":"opus","statusLine":{"type":"command","command":"echo é"}}' > "$CFG/settings.json"
echo 'echo ancien' > "$CFG/statusline.sh"
printf '# Perso' > "$CFG/CLAUDE.md"
install --with-claude-instructions; ok "installation" "$?" 0
install --with-claude-instructions; ok "réinstallation" "$?" 0
ok "autres réglages gardés" "$(setting .model)" opus
ok "refreshInterval" "$(setting .statusLine.refreshInterval)" 2
ok "CLAUDE.md" "$(cat "$CFG/CLAUDE.md")" $'# Perso\n@PROGRESS.md'

# --- Rendu, par la commande réellement écrite dans settings.json
project="$TMP/Projet"
mkdir -p "$project/.git" "$CFG/cache"
echo 'ref: refs/heads/feat/x' > "$project/.git/HEAD"
echo '{"limits":[{"kind":"weekly_scoped","percent":95,"scope":{"model":"Fable"}}]}' > "$CFG/cache/usage.json"
echo full > "$CFG/.caveman-active"
dir="$project"
if command -v cygpath >/dev/null 2>&1; then dir=$(cygpath -m "$dir"); fi
input=$(jq -n --arg dir "$dir" --argjson reset $(($(date +%s) + 7990)) '{
  model: {display_name: "Opus"}, effort: {level: "high"}, session_id: "abc",
  workspace: {current_dir: $dir}, context_window: {used_percentage: 12.7},
  rate_limits: {five_hour: {used_percentage: 75, resets_at: $reset}, seven_day: {used_percentage: 3}}}')
command=$(setting .statusLine.command)
render() { printf '%s' "$input" | "$BASH_BIN" -c "${command/#bash /\"\$BASH\" }" 2>&1 | plain; }
main='feat/x · Opus (high) · Context: 12% · Session: 75% - 2 h 13 min · Week: 3% · Fable: 95% · Caveman: Full'
ok "ligne principale" "$(render)" "$main"
codes=$(printf '%s' "$input" | env -u TERM_PROGRAM "$BASH_BIN" "$CFG/statusline.sh" | grep -o '\[[0-9;]*m' | tr -d '[m' | grep -v '^0$' | tr '\n' ' ')
ok "couleurs" "$codes" "38;2;136;23;152 38;2;97;214;214 38;2;19;161;14 38;2;193;156;0 3;38;2;75;75;71 38;2;19;161;14 38;2;231;72;86 38;2;215;135;0 "
level() { printf '{"context_window":{"used_percentage":%s}}' "$1" | env -u TERM_PROGRAM "$BASH_BIN" "$CFG/statusline.sh" | grep -o '\[[0-9;]*m' | head -1; }
ok "seuils de couleur" "$(for n in 0 69 70 89 90 100; do level $n; done | tr '\n' ' ')" \
  "[38;2;19;161;14m [38;2;19;161;14m [38;2;193;156;0m [38;2;193;156;0m [38;2;231;72;86m [38;2;231;72;86m "
ok "entrée vide" "$(printf '{}' | "$BASH_BIN" "$CFG/statusline.sh" 2>&1 | plain)" "Fable: 95% · Caveman: Full"
echo '{"limits":[{"kind":"weekly_scoped","percent":0,"scope":{"model":"Fable"}}]}' > "$CFG/cache/usage.json"
ok "Fable masqué à 0 %" "$(printf '{}' | "$BASH_BIN" "$CFG/statusline.sh" 2>&1 | plain)" "Caveman: Full"
echo '{"limits":[{"kind":"weekly_scoped","percent":95,"scope":{"model":"Fable"}}]}' > "$CFG/cache/usage.json"

# --- Barres de progression
progress() { (cd "$project" && "$BASH_BIN" "$CFG/progress/bin/progress" "$@"); }
bars() { progress render "$dir" | plain; }
bar5='██████████░░░░░░░░░░'
progress start t 10 --label Test; progress tick t 5
ok "progress tick" "$(render)" "$main"$'\n'"Test $bar5 5/10 50% remaining: calculating…"
progress rm t
echo '[1/4] a [2/4] b' > "$project/j.log"
progress start t 4 --log j.log
ok "progress --log" "$(bars)" "$bar5 2/4 50% remaining: calculating…"
progress start t 2 --log j.log --pattern 'b$'
ok "progress --pattern" "$(bars)" "$bar5 1/2 50% remaining: calculating…"
touch "$project/1.ogg"
progress start t 2 --glob '*.ogg'
ok "progress --glob" "$(bars)" "$bar5 1/2 50% remaining: calculating…"
bars >/dev/null
echo "$(($(date +%s) - 300)) 0" > "$CFG/progress/jobs/t.hist"
ok "temps restant" "$(bars)" "$bar5 1/2 50% remaining: 5 min"
progress done t
ok "progress terminé" "$(bars)$(ls "$CFG/progress/jobs")" ""

# --- Désinstallation
install --uninstall; ok "désinstallation" "$?" 0
ok "statusLine restaurée" "$(setting .statusLine.command)" "echo é"
ok "statusline.sh restauré" "$(cat "$CFG/statusline.sh")" "echo ancien"
ok "CLAUDE.md restauré" "$(cat "$CFG/CLAUDE.md")" "# Perso"
ok "aucun reste" "$(ls -d "$CFG/progress" "$CFG/PROGRESS.md" "$CFG/claude-statusline-backup" 2>/dev/null)" ""

# --- settings.json invalide, puis configuration vierge
echo '{oups' > "$CFG/settings.json"
install 2>/dev/null; ok "JSON invalide refusé" "$?" 1
ok "JSON invalide intact" "$(cat "$CFG/settings.json")" "{oups"
rm -rf "$CFG"
install; ok "configuration vierge" "$?" 0
install --uninstall
ok "retour à vide" "$(setting 'tostring')" "{}"

[ "$fails" = 0 ] && echo "Tout passe." || { echo "$fails échec(s)."; exit 1; }
