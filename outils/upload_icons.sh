#!/usr/bin/env bash
# Envoie les icônes de assets/icones_ui/ sur Roblox (API Open Cloud Assets) et remplit
# src/serverstorage/Icons.luau avec les ids obtenus.
#
# Prérequis :
#   - une clé Open Cloud (Assets API : asset:read + asset:write) dans .roblox-api-key (ignoré par Git)
#   - curl (fourni avec Git Bash et Windows 10+)
# Usage (depuis la racine du projet, dans Git Bash) :
#   bash outils/upload_icons.sh
#
# outils/icons.lock garde les icônes déjà envoyées (fichier = id) : relancer le script n'envoie que les
# nouvelles. Pour renvoyer une icône modifiée, supprime sa ligne du fichier lock.

set -euo pipefail

CREATOR_USER_ID="12031076173"
KEY_FILE=".roblox-api-key"
ICON_DIR="assets/icones_ui"
LOCK_FILE="outils/icons.lock"
ICONS_MODULE="src/serverstorage/Icons.luau"
UI_MODULE="src/shared/Config/UiIcons.luau"
API="https://apis.roblox.com/assets/v1"

# Nom du fichier PNG → id de l'objet dans le jeu (clé de Icons.luau)
declare -A ITEM_IDS=(
	[AcierLeger]=LightSteel
	[BouclierEnFer]=IronShield
	[Debris]=Debris
	[EclatAncien]=AncientShard
	[EpeeBimetal]=BimetalSword
	[EpeeDeQuartz]=QuartzSword
	[EpeeEnCuivre]=CopperSword
	[EpeeEnFer]=IronSword
	[LameAncienne]=AncientBlade
	[LameDAcier]=SteelBlade
	[Lingot_Argent]=SilverIngot
	[Lingot_Cuivre]=CopperIngot
	[Lingot_Fer_lame]=IronIngot
	[MancheEnBois]=WoodenHandle
	[MarteauDuForgeron]=SmithsHammer
	[PiocheAncienne]=AncientPickaxe
	[PiocheEnCuivre]=CopperPickaxe
	[PiocheEnFer]=IronPickaxe
	[QuartzTaille]=CutQuartz
	[TalismanDeChance]=LuckTalisman
	[Bois]=Wood
	[Pierre]=Stone
	[MineraiDeCuivre]=Copper
	[MineraiDeFer]=Iron
	[QuartzBrut]=Quartz
	[MineraiDArgent]=Silver
	[PiocheEnPierre]=StonePickaxe
	[HacheEnCuivre]=CopperAxe
	[PiocheEnArgent]=SilverPickaxe
	[PiocheDuProspecteur]=ProspectorsPickaxe
	[EpeeEnBois]=WoodenSword
	[MasseEnPierre]=StoneMace
	[DagueEnCuivre]=CopperDagger
	[BouclierEnBois]=WoodenShield
	[LanceEnFer]=IronSpear
	[HacheDeGuerreEnFer]=IronWarAxe
	[EpeeEnArgent]=SilverSword
	[DagueDeDebris]=DebrisDagger
	[PiochePorteBonheur]=LuckyPickaxe
	[PetitePotion]=MinorLuckPotion
	[PotionDeChance]=LuckPotion
	[Parchemin]=HintScroll
	[LanterneMineur]=MinersLantern
	# Interface (UiIcons.luau)
	[Piece]=Coin
	[Trefle]=Clover
	[Cadeau]=Gift
	[Livre]=Book
	[Engrenage]=Gear
	[Cloche]=Bell
	[Quete]=Quest
	[Enclume]=Anvil
	[Sac]=Bag
	[Coffre]=Chest
	[Gardien]=Guardian
	# Lucky Shop (640x640) et ses textures (outils/textures_ui.py)
	[Boutique]=Shop
	[DoubleXp]=DoubleXp
	[GrandePotion]=BigPotion
	[GrandSac]=BigBag
	[ChanceServeur]=ServerLuck
	[Huile]=OilFlask
	[Rayons]=Rays
	[Halo]=Glow
	[Scintille]=Sparkle
)
# Icônes affichées aussi par le client, hors inventaire : copiées dans UiIcons.luau sous un second nom
declare -A UI_COPIES=([PetitePotion]=Potion [Parchemin]=Scroll [LanterneMineur]=Lantern)

if [[ ! -s "$KEY_FILE" ]]; then
	echo "Clé introuvable : crée $KEY_FILE avec ta clé Open Cloud." >&2
	exit 1
fi
KEY=$(tr -d '\r\n ' < "$KEY_FILE")
touch "$LOCK_FILE"

json_field() { # json_field <nom> : lit la valeur texte d'un champ JSON sur l'entrée standard
	grep -o "\"$1\":\"[^\"]*\"" | head -n1 | cut -d'"' -f4
}

upload() { # upload <fichier.png> <nom affiché> → affiche l'id de l'asset
	local file="$1" name="$2" response operation result asset_id
	response=$(curl -sS -X POST "$API/assets" -H "x-api-key: $KEY" \
		--form-string "request={\"assetType\":\"Image\",\"displayName\":\"$name\",\"description\":\"Lucky Anvil UI icon\",\"creationContext\":{\"creator\":{\"userId\":\"$CREATOR_USER_ID\"}}}" \
		-F "fileContent=@$file;type=image/png")
	operation=$(echo "$response" | json_field operationId)
	if [[ -z "$operation" ]]; then
		echo "Échec de l'envoi de $file : $response" >&2
		return 1
	fi
	for _ in $(seq 1 30); do
		result=$(curl -sS "$API/operations/$operation" -H "x-api-key: $KEY")
		asset_id=$(echo "$result" | json_field assetId)
		if [[ -n "$asset_id" ]]; then
			echo "$asset_id"
			return 0
		fi
		sleep 2
	done
	echo "Délai dépassé pour $file (opération $operation)" >&2
	return 1
}

uploaded=0
for png in "$ICON_DIR"/*.png; do
	file_name=$(basename "$png" .png)
	item_id="${ITEM_IDS[$file_name]:-}"
	if [[ -z "$item_id" ]]; then
		echo "Ignoré : $file_name.png (pas d'objet associé dans ITEM_IDS)"
		continue
	fi
	asset_id=$(grep "^$file_name=" "$LOCK_FILE" | cut -d= -f2 || true)
	if [[ -z "$asset_id" ]]; then
		echo "Envoi de $file_name.png..."
		asset_id=$(upload "$png" "LuckyAnvil_$file_name")
		echo "$file_name=$asset_id" >> "$LOCK_FILE"
		uploaded=$((uploaded + 1))
	fi
	# Remplace la valeur de l'objet dans Icons.luau (garde le commentaire de fin de ligne)
	sed -i "s|^\t$item_id = \"[^\"]*\",|\t$item_id = \"rbxassetid://$asset_id\",|" "$ICONS_MODULE" "$UI_MODULE"
	ui_id="${UI_COPIES[$file_name]:-}"
	if [[ -n "$ui_id" ]]; then
		sed -i "s|^\t$ui_id = \"[^\"]*\",|\t$ui_id = \"rbxassetid://$asset_id\",|" "$UI_MODULE"
	fi
	echo "  $item_id = rbxassetid://$asset_id"
done

echo "Terminé : $uploaded nouvelle(s) icône(s) envoyée(s). Les images restent grises le temps de la modération Roblox."
