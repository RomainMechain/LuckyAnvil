#!/usr/bin/env bash
# Remplit les badgeId de src/shared/Config/Badges.luau à partir des badges créés sur le Creator Hub.
# Le lien se fait par le nom du badge, qui doit être identique. Lecture publique : aucune clé nécessaire.
# Usage (depuis la racine du projet, dans Git Bash) : bash outils/badges_ids.sh

set -euo pipefail

UNIVERSE_ID="10790567138"
CONFIG="src/shared/Config/Badges.luau"

liste=$(curl -sS "https://badges.roblox.com/v1/universes/$UNIVERSE_ID/badges?limit=100" -H "Accept-Language: en-US")
remplis=0
while IFS= read -r nom; do
	id=$(echo "$liste" | grep -oF -- "\"name\":\"$nom\"" >/dev/null &&
		echo "$liste" | grep -oE '"id":[0-9]+,"name":"[^"]*"' | grep -F -- "\"name\":\"$nom\"" | head -n1 | grep -oE '[0-9]+' | head -n1 || true)
	if [[ -z "$id" ]]; then
		echo "  à créer : $nom"
		continue
	fi
	# la ligne badgeId est juste avant la ligne name
	awk -v nom="$nom" -v id="$id" '
		index($0, "badgeId = ") { attente = $0; next }
		attente != "" { if (index($0, "name = \"" nom "\"")) sub(/[0-9]+/, id, attente); print attente; attente = "" }
		{ print }
	' "$CONFIG" > "$CONFIG.tmp" && mv "$CONFIG.tmp" "$CONFIG"
	echo "  $nom = $id"
	remplis=$((remplis + 1))
done < <(grep -oE '^		name = "[^"]*"' "$CONFIG" | cut -d'"' -f2)
echo "Terminé : $remplis badge(s) reliés."
