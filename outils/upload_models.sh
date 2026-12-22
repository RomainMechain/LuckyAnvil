#!/usr/bin/env bash
# Envoie les modèles FBX de assets/modeles/ sur Roblox (API Open Cloud Assets, type « Model ») et génère
# src/serverstorage/ModelAssets.luau (nom du modèle → id d'asset), chargé en jeu par ModelService.
#
# Prérequis : la même clé que pour les icônes (.roblox-api-key, Assets API : asset:read + asset:write).
# Usage (depuis la racine du projet, dans Git Bash) :
#   bash outils/upload_models.sh            # tous les modèles pas encore envoyés
#   bash outils/upload_models.sh Rocher     # seulement ceux nommés
#
# outils/models.lock garde les modèles déjà envoyés (nom = id) : pour renvoyer un modèle modifié,
# supprime sa ligne puis relance.

set -euo pipefail

CREATOR_USER_ID="12031076173"
KEY_FILE=".roblox-api-key"
MODEL_DIR="assets/modeles"
LOCK_FILE="outils/models.lock"
MODULE="src/serverstorage/ModelAssets.luau"
API="https://apis.roblox.com/assets/v1"

if [[ ! -s "$KEY_FILE" ]]; then
	echo "Clé introuvable : crée $KEY_FILE avec ta clé Open Cloud." >&2
	exit 1
fi
KEY=$(tr -d '\r\n ' < "$KEY_FILE")
touch "$LOCK_FILE"

json_field() { # json_field <nom> : lit la valeur texte d'un champ JSON sur l'entrée standard
	grep -o "\"$1\":\"[^\"]*\"" | head -n1 | cut -d'"' -f4
}

upload() { # upload <fichier.fbx> <nom affiché> → affiche l'id de l'asset
	local file="$1" name="$2" response operation result asset_id
	response=$(curl -sS -X POST "$API/assets" -H "x-api-key: $KEY" \
		--form-string "request={\"assetType\":\"Model\",\"displayName\":\"$name\",\"description\":\"Lucky Anvil model\",\"creationContext\":{\"creator\":{\"userId\":\"$CREATOR_USER_ID\"}}}" \
		-F "fileContent=@$file;type=model/fbx")
	operation=$(echo "$response" | json_field operationId)
	if [[ -z "$operation" ]]; then
		echo "Échec de l'envoi de $file : $response" >&2
		return 1
	fi
	for _ in $(seq 1 60); do
		result=$(curl -sS "$API/operations/$operation" -H "x-api-key: $KEY")
		asset_id=$(echo "$result" | json_field assetId)
		if [[ -n "$asset_id" ]]; then
			echo "$asset_id"
			return 0
		fi
		if echo "$result" | grep -q '"error"'; then
			echo "Erreur pour $file : $result" >&2
			return 1
		fi
		sleep 2
	done
	echo "Délai dépassé pour $file (opération $operation)" >&2
	return 1
}

if [[ $# -gt 0 ]]; then
	files=()
	for name in "$@"; do files+=("$MODEL_DIR/$name.fbx"); done
else
	files=("$MODEL_DIR"/*.fbx)
fi

# Envois en parallèle (4 à la fois) : chaque envoi écrit son résultat, les échecs sont listés à la fin
send_one() {
	local fbx="$1" name asset_id
	name=$(basename "$fbx" .fbx)
	if asset_id=$(upload "$fbx" "LuckyAnvil_$name"); then
		echo "$name=$asset_id" >> "$LOCK_FILE"
		echo "  $name = $asset_id"
	else
		echo "ÉCHEC : $name (relance le script pour réessayer)" >&2
	fi
}

before=$(wc -l < "$LOCK_FILE")
for fbx in "${files[@]}"; do
	if grep -q "^$(basename "$fbx" .fbx)=" "$LOCK_FILE"; then
		continue
	fi
	while (($(jobs -rp | wc -l) >= 4)); do wait -n || true; done
	send_one "$fbx" &
done
wait
uploaded=$(($(wc -l < "$LOCK_FILE") - before))

# Régénère le module à partir du fichier lock (trié par nom)
{
	echo "--!strict"
	echo "-- GÉNÉRÉ par outils/upload_models.sh : ne pas modifier à la main."
	echo "-- Nom du modèle FBX (assets/modeles/) → id de l'asset Roblox, chargé par ModelService."
	echo ""
	echo "return table.freeze({"
	sort "$LOCK_FILE" | while IFS='=' read -r name id; do
		[[ -n "$name" ]] && printf '\t%s = %s,\n' "$name" "$id"
	done
	echo "})"
} > "$MODULE"

echo "Terminé : $uploaded modèle(s) envoyé(s). $MODULE mis à jour."
