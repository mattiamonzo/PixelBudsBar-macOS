#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="CHANGELOG.md"
CUR_BUILD="$(cat .build_number 2>/dev/null || echo "")"

map_msg() {
  local raw="$1"
  local msg
  msg="$(echo "$raw" | sed -E 's/^(feat|fix|chore|refactor|perf|ui|docs|style)(\([^)]*\))?:\s*//I')"

  case "$raw" in
    feat*|ui*)       echo "Novità: $msg" ;;
    fix*)            echo "Correzione: $msg" ;;
    perf*|refactor*) echo "Ottimizzazione: $msg" ;;
    *)               echo "$msg" ;;
  esac
}

{
  echo "# Novità di Pixel Buds Bar"
  echo ""

  if [[ -n "$CUR_BUILD" ]]; then
    echo "## Versione 0.2.${CUR_BUILD}"
    echo "- Aggiornamento build e allineamento interfaccia."
    echo ""
  fi

  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "## Cronologia recente"
    git log --no-merges -n 20 --date=short --format='%ad|%s' | while IFS='|' read -r date subj; do
      # Salta commit puramente tecnici se vuoi
      case "$subj" in
        *"WIP"*|*"wip"*|*"merge"*|*"Merge"*) continue ;;
      esac
      clean="$(map_msg "$subj")"
      echo "- ($date) $clean"
    done
  fi
} > "$OUT"

echo "Scritto $OUT"
