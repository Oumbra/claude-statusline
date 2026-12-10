#!/bin/bash
# Statusline Claude Code : branche git · modèle (effort) · contexte · session (5 h, + durée avant reset) · semaine (7 j) · Fable (7 j) · Caveman.
# Sous Windows (MSYS), chaque programme externe coûte ~150 ms : le rendu doit rester bien sous le
# refreshInterval (2 s), sinon chaque rafraîchissement annule le précédent et rien ne s'affiche.
# D'où : un seul appel jq, branche git et badge Caveman lus en bash pur, horloge $EPOCHSECONDS.
# Compatible Windows (Git Bash), Linux et macOS : bash 3.2 (celui de macOS) n'a ni $EPOCHSECONDS
# ni ${x,,} / ${x^}, d'où les replis ci-dessous.
CFG="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
input=$(cat)
now=${EPOCHSECONDS:-$(date +%s)}

# Quota hebdomadaire Fable : absent de l'entrée statusline (seuls five_hour / seven_day y sont
# exposés), lu via l'API OAuth d'usage (même source que /usage), en cache 60 s pour ne pas
# appeler l'API à chaque rendu. Silencieux si pas de token, pas de réseau ou pas de quota Fable.
# Le token est lu dans .credentials.json ou, sous macOS, dans le trousseau.
cred="$CFG/.credentials.json"
cache="$CFG/cache/usage.json"
[ -f "$cache" ] || { mkdir -p "${cache%/*}"; : > "$cache"; }
if [ -r "$cred" ] || [[ $OSTYPE == darwin* ]]; then
  mtime=$(stat -c %Y "$cache" 2>/dev/null || stat -f %m "$cache" 2>/dev/null || echo 0)
  if [ $((now - mtime)) -ge 60 ]; then
    touch "$cache"  # même en échec : pas de nouvel appel avant 60 s
    # En arrière-plan : le rendu courant lit l'ancien cache, le suivant aura le nouveau.
    (
      if [ -r "$cred" ]; then json=$(cat "$cred")
      else json=$(security find-generic-password -s "Claude Code-credentials" -w); fi
      token=$(printf '%s' "$json" | jq -r '.claudeAiOauth.accessToken // empty')
      token=${token%$'\r'}
      # Token passé par l'entrée standard : il n'apparaît pas dans la liste des processus.
      [ -n "$token" ] && fresh=$(printf 'header = "Authorization: Bearer %s"\n' "$token" \
        | curl -sf --max-time 3 -K - -H "anthropic-beta: oauth-2025-04-20" \
          https://api.anthropic.com/api/oauth/usage) \
        && printf '%s' "$fresh" > "$cache.tmp" && mv -f "$cache.tmp" "$cache"
    ) >/dev/null 2>&1 &
  fi
fi

# Un seul jq : entrée statusline + cache d'usage, une valeur par ligne (vide si absente).
# Fable : ligne « weekly_scoped » (quota par modèle) dont un libellé mentionne Fable, dans `.limits`
# (format serveur récent) ou `.model_scoped` (ancien) ; 0-100 dans les deux cas.
{
  IFS= read -r model; IFS= read -r dir; IFS= read -r ctx; IFS= read -r five_h
  IFS= read -r five_h_reset; IFS= read -r week; IFS= read -r session_id; IFS= read -r fable; IFS= read -r effort
} < <(printf '%s' "$input" | jq -rs '
  (.[0] // {}) as $i | (.[1] // {}) as $u |
  ($i.model.display_name, ($i.workspace.current_dir // $i.cwd), $i.context_window.used_percentage,
  $i.rate_limits.five_hour.used_percentage, $i.rate_limits.five_hour.resets_at,
  $i.rate_limits.seven_day.used_percentage, $i.session_id,
  (([$u.limits // [] | .[] | select(.kind == "weekly_scoped" and ([.. | strings] | any(test("fable"; "i"))))][0].percent)
    // ([$u.model_scoped // [] | .[] | select(.display_name | test("fable"; "i"))][0].utilization)),
  $i.effort.level)
  | . // ""' - "$cache" 2>/dev/null)
for v in model dir ctx five_h five_h_reset week session_id fable effort; do  # jq Windows : fins de ligne CRLF
  printf -v "$v" '%s' "${!v%$'\r'}"
done

# Couleurs RGB fixes (palette Campbell de Windows Terminal) : les codes ANSI de base (31, 32…)
# changeraient de teinte selon le thème du terminal.
magenta='38;2;136;23;152' cyan='38;2;97;214;214' green='38;2;19;161;14' yellow='38;2;193;156;0'
red='38;2;231;72;86' orange='38;2;215;135;0' gray='38;2;75;75;71'
# Terminal.app de macOS n'affiche pas toujours le RGB : teintes les plus proches parmi 256.
if [ "${TERM_PROGRAM:-}" = Apple_Terminal ] && [ "${COLORTERM:-}" != truecolor ]; then
  magenta='38;5;90' cyan='38;5;80' green='38;5;34' yellow='38;5;178' red='38;5;203' orange='38;5;172' gray='38;5;238'
fi

# pct <libellé> <valeur> : « libellé N% » coloré vert / jaune ≥ 70 / rouge ≥ 90.
pct() {
  local label=$1 p=${2%.*} c
  if   [ "$p" -ge 90 ]; then c=$red
  elif [ "$p" -ge 70 ]; then c=$yellow
  else                       c=$green; fi
  printf '%s \033[%sm%s%%\033[0m' "$label" "$c" "$p"
}

# reset_in <epoch> : durée restante au format français « 2 h 13 min » / « 45 min », en gris #4b4b47
# italique ; vide si déjà passée.
reset_in() {
  local left=$(( ${1%.*} - now )) h m
  [ "$left" -le 0 ] && return
  h=$((left / 3600)); m=$((left % 3600 / 60))
  if [ "$h" -gt 0 ]; then printf '\033[3;%sm%d h %02d min\033[0m' "$gray" "$h" "$m"
  else                     printf '\033[3;%sm%d min\033[0m' "$gray" "$m"; fi
}

# git_branch <dossier> : remonte jusqu'au .git et lit HEAD en bash pur ; git seulement pour les
# cas rares (worktree/sous-module où .git est un fichier, HEAD détaché).
git_branch() {
  local d=${1//\\//} head
  while [ -n "$d" ]; do
    if [ -f "$d/.git/HEAD" ]; then
      IFS= read -r head < "$d/.git/HEAD"
      if [[ $head == "ref: refs/heads/"* ]]; then printf '%s' "${head#ref: refs/heads/}"
      else git -C "$d" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null; fi
      return
    elif [ -e "$d/.git" ]; then
      git -C "$d" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null
      return
    fi
    [[ $d == */* ]] || return
    d=${d%/*}
  done
}

parts=()
if [ -n "$dir" ]; then
  branch=$(git_branch "$dir")
  [ -n "$branch" ] && parts+=("$(printf '\033[%sm%s\033[0m' "$magenta" "$branch")")
fi

[ -n "$model" ] && parts+=("$(printf '\033[%sm%s\033[0m' "$cyan" "$model${effort:+ ($effort)}")")

[ -n "$ctx" ]    && parts+=("$(pct Context: "$ctx")")
if [ -n "$five_h" ]; then
  session=$(pct Session: "$five_h")
  [ -n "$five_h_reset" ] && left=$(reset_in "$five_h_reset") && [ -n "$left" ] && session+=" - $left"
  parts+=("$session")
fi
[ -n "$week" ]   && parts+=("$(pct Week: "$week")")
[ "${fable%.*}" -gt 0 ] 2>/dev/null && parts+=("$(pct Fable: "$fable")")

# Badge Caveman « Caveman: Lite | Full | Ultra » : même logique que caveman-statusline.sh du plugin
# (mode de la session, sinon drapeau global ; liens symboliques et valeurs inconnues refusés ;
# off = rien), réécrite en bash pur pour éviter ses ~600 ms de sous-processus.
[[ $session_id =~ ^[A-Za-z0-9_-]{1,128}$ ]] || session_id=""
flag="$CFG/.caveman-active"
[ -n "$session_id" ] && [ -f "$CFG/.caveman-sessions/$session_id.mode" ] && flag="$CFG/.caveman-sessions/$session_id.mode"
if [ -f "$flag" ] && [ ! -L "$flag" ]; then
  IFS= read -r -n 64 mode < "$flag"
  if [ "${BASH_VERSINFO[0]}" -ge 4 ]; then mode=${mode,,}
  else mode=$(printf '%s' "$mode" | tr '[:upper:]' '[:lower:]'); fi
  mode=${mode//[^a-z0-9-]/}
  case "$mode" in
    lite|full|ultra|wenyan-lite|wenyan|wenyan-full|wenyan-ultra|commit|review|compress)
      if [ "${BASH_VERSINFO[0]}" -ge 4 ]; then mode=${mode^}
      else mode=$(printf '%s' "${mode:0:1}" | tr '[:lower:]' '[:upper:]')${mode:1}; fi
      parts+=("$(printf '\033[%smCaveman: %s\033[0m' "$orange" "$mode")") ;;
  esac
fi

out=""
for p in "${parts[@]}"; do
  [ -n "$out" ] && out+=" · "
  out+="$p"
done

# Traitements de fond du projet de la session (~/.claude/progress, commande `progress`) : une ligne
# par traitement sous la ligne principale (barre, pourcentage, temps restant estimé), recalculée à
# chaque rendu (refreshInterval de settings.json) ; rien si aucun traitement en cours.
progress_bin="$CFG/progress/bin/progress"
if [ -f "$progress_bin" ] && compgen -G "$CFG/progress/jobs/*.job" >/dev/null; then
  prog=$(bash "$progress_bin" render "${dir:-$PWD}" 2>/dev/null)
  [ -n "$prog" ] && out+=$'\n'"$prog"
fi
printf '%s' "$out"
