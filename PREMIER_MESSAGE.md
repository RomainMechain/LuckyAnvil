# Premier message à coller dans Claude Code

Ouvre Claude Code à la racine du dépôt (là où se trouve `CLAUDE.md`), puis colle ce message :

---

Salut ! On démarre le développement de Lucky Anvil, mon jeu Roblox. Lis d'abord `CLAUDE.md`, puis `docs/01_game_design.md`, `docs/02_recettes_v1.md` et `docs/03_economie_v1.md`.

Objectif de cette séance : le premier jalon de la V1, **miner un filon et forger une épée dans une scène de test**.

Procède dans cet ordre, en t'arrêtant après chaque étape pour que je teste dans Studio :

1. Crée la structure Rojo décrite dans `CLAUDE.md` (`default.project.json`, dossiers `src/`), avec Luau strict.
2. Écris les modules de config à partir des docs : ressources, raretés, professions, économie, et les 30 recettes dans `ServerStorage` (jamais côté client).
3. Écris `RarityRoll` en fonction pure, plus un script de test qui fait 100 000 tirages et compare aux pourcentages théoriques (niveau 1, 25, 50, 100).
4. Fais une version minimale de la récolte (un nœud de cuivre qu'on mine, qui donne une ressource et de l'XP) et de l'établi côté serveur (recette vérifiée, tirage de rareté, objet donné), avec un inventaire gardé en mémoire pour l'instant (la sauvegarde viendra après).

Pour chaque étape, dis-moi précisément comment la tester dans Studio. Fais un commit Git quand une étape marche.

---

## Avant de lancer

- Crée le dépôt Git et copie-y tout le contenu de ce pack.
- Les modèles sont dans `assets/modeles/` : importe-les dans Studio avec l'importeur 3D quand Claude Code te le demande (vérifie l'échelle : une épée fait 4 à 5 studs).
- Si tu veux que Claude Code agisse directement dans Studio, regarde comment brancher le serveur MCP de Roblox Studio.
