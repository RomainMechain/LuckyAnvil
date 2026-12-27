# Lucky Anvil — jeu Roblox de récolte et de forge

Jeu Roblox (mobile d'abord) : le joueur récolte des ressources de plus en plus rares, découvre des **recettes cachées** à l'établi et monte ses métiers (Mineur, Forgeron) pour avoir plus de chances d'obtenir des raretés élevées. Objectif : un jeu dans les codes Roblox, rentable via gamepasses et boosts.

**Identité du jeu = la découverte et la chance**, pas le combat. Un concurrent existe (The Forge, RPG de forge centré sur le combat) : tout ce qui renforce la découverte des recettes cachées passe en priorité.

## Documents de référence (à lire avant de coder une fonctionnalité)

| Fichier | Contenu |
| --- | --- |
| `docs/01_game_design.md` | Concept, boucle, zones, métiers, formule de rareté, recettes cachées, traits, social, monétisation, architecture, périmètre V1 |
| `docs/02_recettes_v1.md` | Règles de l'établi, 8 ressources, 21 recettes connues, 10 recettes cachées avec indices |
| `docs/03_economie_v1.md` | Courbe d'XP, XP par action, prix de vente, dépenses en pièces, récompense quotidienne |
| `docs/04_direction_artistique.md` | Style visuel, rareté visuelle, fiche de chaque modèle |
| `docs/05_couleurs_et_materiaux.md` | Couleur RVB et matériau Roblox de chaque pièce de modèle |
| `docs/maquettes_ui/` | Captures des maquettes d'interface (HUD, établi, livre de recettes, drop Mythique, boutique) |

En cas de doute, les docs font foi. Si une règle des docs est incohérente ou impossible à coder, le signaler plutôt que d'inventer.

## Stack

- **Luau** avec `--!strict` en tête de chaque script.
- **Rojo** (installé via Rokit) : le code vit dans `src/`, synchronisé dans Studio avec `rojo serve`.
- **Git** : petits commits, un par étape qui fonctionne.
- Sauvegarde : ProfileStore ou ProfileService (au choix, à justifier), par-dessus DataStoreService.

## Architecture cible

```text
src/
  server/                  -> ServerScriptService
    Services/
      DataService          profil joueur (pièces, inventaire, XP, recettes découvertes, zones, série)
      HarvestService       nœuds, récolte, nœuds Purs et Anciens, réapparition
      CraftService         établi : vérification de recette, tirage rareté + traits, 1re découverte
      ProgressionService   XP, niveaux, paliers, déblocage des zones
      TradeService         (V2)
      MonetizationService  gamepasses, dev products
  serverstorage/           -> ServerStorage
    Recipes                TOUTES les recettes (jamais envoyées au client)
  shared/                  -> ReplicatedStorage
    Config/                Resources, Rarities, Traits, Professions, Zones, Economy
    Shared/RarityRoll      formule de chance (fonction pure, testée)
    Remotes/
  client/                  -> StarterPlayerScripts
    Controllers/           UIController, CraftController, HarvestController
```

## Règles techniques non négociables

1. **Tout ce qui a de la valeur se décide côté serveur** : tirages de rareté et de traits, vérification des recettes, gains d'XP et de pièces, inventaire.
2. **Les recettes cachées ne quittent jamais le serveur** tant que le joueur ne les a pas découvertes. Le client ne reçoit que ses recettes découvertes.
3. Le client envoie seulement les ingrédients posés (types + quantités). Le serveur vérifie qu'il les possède.
4. **Recette = types ET quantités exacts**, ordre des emplacements indifférent (3 emplacements max).
5. Chaque RemoteEvent vérifie : distance au nœud ou à l'établi, délai entre deux actions, quantités cohérentes.
6. **Toutes les données d'équilibrage sont dans des ModuleScripts de config** (une seule source de vérité), jamais en dur dans la logique.
7. `RarityRoll` est une **fonction pure** : `roll(niveau, bonus, rng) -> rareté`, testable hors Roblox avec un RNG injecté.

## Formules clés (détail dans les docs)

- Chances de base : Commun 60 %, Peu commun 25 %, Rare 10 %, Épique 4 %, Légendaire 0,9 %, Mythique 0,1 %.
- `chance = 1 + 0.02 × niveau + bonus` ; `poids_i = base_i × chance^i` (Commun = 0 … Mythique = 5), puis normalisation. Plafond sur `chance` (à définir) pour garder le Mythique rare.
- Contrôle : niveau 50 sans bonus → Mythique ≈ 1,6 % ; niveau 9 + Talisman (×1,24) → Mythique ≈ 0,25 %.
- XP pour passer du niveau n à n+1 : `25 × n^1.5`.
- XP de récolte : Bois/Pierre 5, Cuivre 8, Fer 15, Quartz 20, Argent 25, × `Economy.Harvest.NodeXpMult` (1,5) ; nœud Pur ×2, Ancien ×10 + Éclat ancien.
- XP de craft : somme de l'XP des ressources brutes × bonus de rareté (×1, ×1,5, ×2, ×3, ×5, ×10) ; intermédiaire = moitié ; échec = 5 XP ; 1re découverte = 200 + 25 × niveau requis.
- Prix de vente : 1,5 × valeur des ressources × multiplicateur de rareté (×1, ×1,5, ×2,5, ×5, ×15, ×50) ; recettes cachées ×2.

## Modèles 3D (`assets/modeles/`)

- 37 modèles FBX, **une MeshPart par couleur**, nommée d'après sa matière (`Fer_lame`, `Fer_clair`, `Manche`, `Quartz`, `Turquoise`…). Un script peut donc recolorer une partie précise (ex. la lame selon la rareté).
- Poignée des armes et outils à l'origine ; décors (arbre, rochers, filons, établi) avec l'origine au sol.
- Pièces lumineuses (`Braises`, `Turquoise`, `Coeur`, `Lueur`, `Metal_chaud`) → matériau Neon + PointLight de la même couleur. `Quartz` → Glass. `Emplacements` de l'établi → Neon seulement quand un ingrédient est posé.
- Le `Lingot` est un seul modèle, à recolorer en cuivre, fer ou argent.
- Les scripts Blender qui génèrent les modèles sont dans `outils/blender/` (bibliothèque `lowpoly.py`).

## Interface

- Textes du jeu **en anglais** (public mondial). Polices Luckiest Guy (titres) et Lilita One (texte), dans `assets/identite/`.
- Style : boutons « 3D » (contour épais `#1a0f2e`, ombre en dessous), panneaux violet nuit `#2b1e4d`, couleurs de rareté : Commun `#b4bcc6`, Peu commun `#4fd65a`, Rare `#3aa0ff`, Épique `#c27aff`, Légendaire `#ffbf1f`, Mythique `#ff3b5c`.
- Cibles tactiles ≥ 44 px, interface pensée pour le mobile en paysage.

## Périmètre V1 (dans l'ordre)

1. [x] Structure Rojo + configs (ressources, raretés, 30 recettes, économie)
2. [x] `RarityRoll` + test statistique (100 000 tirages ≈ table théorique)
3. [x] Sauvegarde du profil
4. [x] Récolte (nœud, XP, réapparition, nœuds Purs/Anciens)
5. [x] Établi serveur (recette, tirage, traits, échec, 1re découverte + annonce serveur)
6. [x] Progression (niveaux, paliers, accès Mine profonde)
7. [x] UI minimale : inventaire, établi, livre de recettes, drop rare
8. [x] Récompense quotidienne, 1 gamepass (XP ×2), 1 dev product (potion de chance)
9. [x] Map V1 : Prairie + Mine profonde + hub (ville : forge, marchand, boutique, fontaine, records)

### Ajouts après la V1

- [x] Grande map (vallée, forêts, carrière, canyon, ferme, lac, galeries) : `serverstorage/MapLayout` + `serverstorage/Tools/MapBuilder` ; lieux nommés dans `Config/World`
- [x] Village vivant : `VillagerService` (rumeurs), `VillagerController`, `AmbienceController` (jour/nuit, animaux, sons), `Config/Villagers`
- [x] Sprint illimité (`Config/Movement`), combo et point faible à la récolte (`Shared/Combo`, `Economy.Harvest`)
- [x] Équipement : emplacement Trinket (Talisman), effets des objets équipés dans `EquipmentService.effects`, rareté visible sur l'outil tenu
- [x] Objectif suivant + repère (`Shared/Objective`, fonction pure, `ObjectiveController`)
- [x] Commandes du village (`OrderService`, `Config/Orders`) : jamais de recette cachée demandée
- [x] Événement « filon ancien » partagé (`AncientEventService`, `Config/AncientEvent`), à lancer avec `!event`

- [x] Histoire de la Grande Enclume : quêtes (`QuestService`, `serverstorage/Quests`), intro et dialogues (`IntroController`, `DialogController`)
- [x] Pages perdues : bonus à vie (`Config/Secrets`), pouvoirs uniques (`serverstorage/Equipment`), rotonde (`SecretHallController`), premier découvreur mondial (`SecretService`, store séparé en Studio)
- [x] Forge en un clic depuis l'enclume seulement (`CraftController`), scène animée (`client/ForgeScene`), sans mini-jeu
- [x] Cartes d'annonce en file d'attente (`PopupController`) et bilan du filon ancien
- [x] Confort : options, cloche de rappel (`PlayerToolsService`, `ToolsController`), recyclage, maîtrise, chaleur de l'enclume

- [x] Sac (`BagController`) et livre (`RecipeBookController`) refaits, morceaux communs dans `UI/Cards`, badges NEW (`client/Novelty`), objets protégés
- [x] Nœuds plus longs, cassure par étapes et cœur caché (`HarvestService.tryReveal`), nuits d'étoiles filantes (`DayCycle.starfall`, `StarfallController`)
- [x] Journal des expériences (`CraftService.journal`), reforge des traits (`ReforgeService`, `client/ReforgePanel`), défis du jour (`ChallengeService`, `Config/Challenges`)

- [x] Luck Potion conforme aux règles Roblox : fenêtre LUCK avec chances exactes (`LuckController`, `RarityRoll.odds`), vente fermée aux joueurs restreints (`MonetizationService`, attribut `PaidLuckAllowed`)
- [x] Mesures (`TrackingService`) : entonnoir des nouveaux joueurs, pièces, objets forgés, secrets. Ne jamais renuméroter les étapes après publication ; tout `DataService.addCoins` donne sa source
- [x] Premières minutes resserrées (`serverstorage/Quests`) et premier objet Rare garanti (`Economy.Craft.FirstItemRarity`)

- [x] Les Profondeurs, expédition sous le vieux puits : `DepthsService` (déroulement), `serverstorage/DepthsRooms` (salles), `Shared/DepthsLayout` et `Shared/DepthsRules` (plans et règles, fonctions pures), `Config/Depths`, `DepthsController` et `client/DepthsFx`

- [x] Jouer entre amis : bouton INVITE (`FriendsController`) et bonus d'XP par ami présent (`FriendService`, `Economy.Friends`), jamais de bonus de chance
- [x] Boutique Robux LUCKY SHOP (`LuckyShopController`, `Config/LuckyShop` : une fiche par article, `client/RobuxStore` : prix réels et achats, `UI/Flair` : reflets et rayons). Les commandes tactiles de Roblox sont cachées tant qu'une fenêtre est ouverte (`UIController`)
- [x] Grand sac (gamepass BigBag, taille du sac ×2) et chance de serveur (`ServerLuckService`, `Shared/ServerLuck` : +0,25 pour tous pendant 10 min)
- [x] Fiole d'huile (`Config/Depths.Flask`, `DepthsRelight`) : lanterne éteinte, expédition en pause, remonter ou rallumer. Garde-fous à garder : une relance par expédition, choix gratuit aussi visible que le payant, pas de compte à rebours
- [x] Badges Roblox (`AchievementService`, `Config/Badges`) : buts lus dans le profil, images générées par `outils/badges_icones.py`, ids remplis par `outils/badges_ids.sh`

Tests à plusieurs joueurs simulés, sans personne : `src/server/Dev/MultiTest.server.luau` (`"Multi"` à 3 joueurs, `"Tutorial"` pour un nouveau joueur, `"Depths"` pour les Profondeurs), à lancer depuis la barre de commande. À relancer après tout changement de la récolte, de la forge, des quêtes ou du filon ancien.

Essayer soi-même sans toucher à sa sauvegarde : attribut `MockProfiles` = true sur ServerStorage avant Play (à retirer ensuite). Le profil est alors vierge et jamais enregistré ; le classement de Studio est séparé du vrai.

Outils de test : les commandes sont listées en tête de `src/server/Dev/DevTools.server.luau` (`!quest n`, `!secret n`, `!daily next`, `!event`, `!stars`, `!tasks done`…).

**Premier jalon : miner un filon et forger une épée dans une scène de test.**

## Façon de travailler

- Avancer par petites étapes testables dans Studio ; expliquer comment tester chaque étape.
- Ne pas coder plusieurs systèmes à la fois.
- Après chaque étape : commit Git avec un message clair.
- Le développeur est en école d'ingénieurs (génie logiciel) : expliquer les choix d'architecture brièvement, sans noyer sous le détail.

## Décisions encore ouvertes

- Prix en Robux des gamepasses et boosts (notés `[PRICE]` dans les maquettes).
- Contenu du Starter Pack (proposé : 2× XP 1 h, 3 potions de chance, 1 parchemin d'indice).
- Plafond du multiplicateur de chance.

## Idées pour renforcer la découverte (après la V1)

- Recette secrète de la semaine, la même sur tous les serveurs, avec classement mondial des premiers découvreurs.
- Indices partagés entre les joueurs d'un même serveur.
- Nom du premier découvreur gravé sur l'objet et visible dans la vitrine.
