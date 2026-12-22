#!/usr/bin/env bash
# Génère des modèles en parallèle : bash outils/blender/rendre.sh <script.py> <dossier> <nom> <nom>...
# (4 processus Blender ; RENDU_TAILLE et RENDU_SAMPLES règlent la qualité des aperçus)
BLENDER="${BLENDER:-/e/instalation jeu/blender/blender.exe}"
script="$1"; out="$2"; shift 2
mkdir -p "$out"
N=4; i=0; declare -a lots
for nom in "$@"; do lots[$((i % N))]+=" $nom"; i=$((i + 1)); done
for lot in "${lots[@]}"; do
	"$BLENDER" -b --python "$script" -- "$out" $lot 2>&1 | grep -aE "MODELE|Traceback|Error|File .*(modeles|briques|lowpoly)" | grep -av "Synchronizing" &
done
wait
