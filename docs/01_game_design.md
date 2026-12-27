# Document de game design — Jeu de craft Roblox

Dec 16, 2026 · @Romain

## Concept

Un jeu Roblox de récolte et de forge : le joueur récolte des ressources de plus en plus rares, découvre des recettes cachées et monte ses métiers pour avoir plus de chances de crafter des objets de haute rareté.

- **Pitch** : « Mine, forge, découvre. Sois le premier du serveur à sortir une arme Mythique. »
- **Genre** : simulateur de craft avec progression par métiers, dans la lignée des jeux de minage et de forge qui marchent sur Roblox.
- **Public cible** : joueurs Roblox de 10 à 16 ans, surtout sur mobile, qui aiment collectionner, progresser et montrer leurs objets rares.
- **Sessions** : courtes (10 à 20 minutes), avec toujours un objectif proche à atteindre.
- **Nom** : Lucky Anvil. On évite le mot « Forge » parce que The Forge, un gros succès Roblox, a déjà la boucle miner-forger : le nom met en avant la chance et les recettes cachées.

## Histoire : la Grande Enclume

Maître Aldric a disparu, et la Grande Enclume du village s'est éteinte. Son livre de recettes a été déchiré en 10 **pages perdues** : ce sont les 10 recettes cachées. Le joueur est le nouvel apprenti, et chaque page retrouvée rallume une rune de la Grande Enclume, au centre du village.

- **Chapitre 1, l'apprentissage** (environ 3 minutes avec Bram) : récolter, forger, deviner un premier secret, voir la rune s'allumer, vendre, livrer une commande.
- **Chapitre 2** : le cuivre, puis l'ouverture de la Mine profonde.
- **Chapitre 3** : le fer, 3 pages, la pioche en argent.
- **Chapitre 4** : 6 pages, puis les 10 : la Grande Enclume est rallumée.

Chaque quête donne une récompense. Les textes et les gains sont dans `src/serverstorage/Quests.luau`.

## Boucle de jeu

**Récolter → Crafter → Gagner de l'XP → Plus de chance de rareté → Nouvelle zone (ressources plus rares) → Récolter…**
Les recettes cachées alimentent l'étape « Crafter ».

Le joueur récolte, crafte, gagne de l'XP dans son métier, ce qui augmente ses chances de rareté et lui ouvre une zone aux ressources plus rares. Les recettes cachées s'ajoutent à cette boucle et donnent un objectif de découverte à chaque session.

Le joueur doit toujours avoir un objectif proche (le prochain niveau, la prochaine zone) et un rêve lointain (sortir un Mythique, être le premier à découvrir une recette).

## Zones et ressources

Le monde est découpé en 5 zones, chacune avec des ressources plus rares que la précédente. On débloque une zone avec un outil et un niveau de métier.

| Zone | Ressources | Condition d'accès |
| --- | --- | --- |
| Prairie | Bois, pierre, cuivre | Départ |
| Mine profonde | Fer, argent, quartz | Pioche en cuivre + Mineur niveau 10 |
| Volcan | Obsidienne, or, rubis | Pioche en fer + Mineur niveau 25 |
| Grotte de cristal | Mithril, saphir | Pioche en rubis + Mineur niveau 40 |
| Abysses | Adamantite, étoile noire | Pioche en mithril + Mineur niveau 60 |

**Nœuds rares** : chaque nœud de récolte a une petite chance d'apparaître en version améliorée, qui donne de meilleurs crafts.

- **Normal** : ressource de base
- **Pur** (environ 5 %) : bonus de rareté au craft
- **Ancien** (environ 0,5 %) : gros bonus de rareté, effet visuel brillant, annonce dans le chat local

Les nœuds réapparaissent après quelques secondes. Les nœuds Anciens sont partagés : le premier qui les mine les récupère, ce qui crée de petites courses entre joueurs.

## Les Profondeurs

Expédition en solo de 3 à 5 minutes, sous le vieux puits du village. Elle s'ouvre au niveau 3 de Mineur et sert à deux choses : casser la routine de la récolte par une suite de choix risqués, et donner un rôle aux armes forgées.

**Déroulement**

1. Le joueur descend avec une **lanterne du mineur** (2 cuivres + 2 bois à l'enclume), consommée à chaque descente. Bram offre la première. Une lanterne Pure ou Ancienne dure plus longtemps.
2. L'huile baisse sans arrêt, et de plus en plus vite en profondeur. Chaque étage est une salle différente à chaque descente.
3. Les portes sont fermées à l'arrivée. On les ouvre en cassant 3 nœuds, en brisant le gardien, ou en ouvrant le coffre (ou en étudiant la fresque) : descendre se mérite, courir tout droit ne sert à rien.
4. Au bout de la salle, trois portes : **Filon** (beaucoup de minerai, son nom est écrit sur la porte), **Gardien** (le meilleur butin et de l'huile, mais il se défend), **Mystère** (coffre, piège, ou fresque avec l'énigme d'une recette cachée). Jamais deux Mystères de suite : un second filon remplace la porte.
5. À côté des portes, une corde, toujours accessible sauf pendant un combat ou un éboulement : remonter, c'est **garder tout** le butin.
6. Si la lanterne s'éteint, le joueur **perd la moitié du butin de l'expédition, jamais ce qu'il avait avant**. Mourir ou quitter le jeu compte comme une lanterne éteinte.

**Le gardien** : une statue de pierre qui ne craint que l'arme équipée (sans arme, la pioche fait la moitié des dégâts). Il annonce ses coups par des zones rouges au sol. Être touché renverse de l'huile : pas de points de vie, pas de mort. C'est un obstacle de récolte, pas un combat : le jeu reste centré sur la découverte et la chance.

**Trois ambiances** : grottes naturelles (étages 1 et 2), cavernes de cristal (3 à 5), puis les ruines de Maître Aldric (6 et plus).

**Le butin** va dans une sacoche à part et n'entre dans le sac qu'au retour, même au-delà de sa taille. Le record de profondeur est sauvegardé et rapporte des pièces à chaque nouvel étage atteint.

**Lanterne éteinte : la fiole d'huile.** Quand la lanterne s'éteint (temps écoulé ou coups du gardien), tout se met en pause et le joueur choisit : remonter avec la moitié du butin, ou rallumer la lanterne sur place avec une fiole (demi-réservoir, butin intact). La fiole se gagne (une offerte par Bram avec la première lanterne, une à chaque record multiple de 5 étages) ou s'achète en Robux, au moment du choix ou dans la boutique.

Payer pour ne pas perdre peut vite être vécu comme un piège. Les garde-fous ne se négocient donc pas :

- **une seule relance par expédition**, gratuite ou payante : on ne paie jamais en boucle, et les records gardent un sens ;
- le choix gratuit est aussi grand et aussi visible que le choix payant, et chacun dit exactement ce qu'on garde ;
- aucun compte à rebours : l'expédition est en pause ;
- sans fiole et avec une sacoche vide, rien n'est proposé à la vente ;
- un achat arrivé trop tard n'est pas perdu : la fiole reste dans le sac.

La lanterne elle-même ne se vend pas en Robux. La mort du personnage, elle, met toujours fin à l'expédition.

**Plus tard** : classement mondial de profondeur, objet exclusif des grands fonds, expéditions entre amis.

## Métiers et progression

Chaque métier a son propre niveau, de 1 à 100. Monter un métier augmente la chance d'obtenir de la rareté dans ce métier.

| Métier | Ce qu'il fait | Bonus en montant de niveau | Version |
| --- | --- | --- | --- |
| Mineur | Récolte minerais et pierres | Vitesse de récolte, chance de nœuds Purs et Anciens | V1 |
| Forgeron | Forge armes et outils | Chance de rareté sur les armes et outils | V1 |
| Bûcheron | Récolte le bois | Vitesse, chance de bois rare | V2 |
| Joaillier | Crée bagues et amulettes | Chance de rareté sur les bijoux | V2 |
| Alchimiste | Crée des potions | Durée et puissance des potions | V3 |

**Gain d'XP** : récolter et crafter donnent de l'XP dans le métier concerné. Un craft rare donne plus d'XP, et la première découverte d'une recette donne un gros bonus.

**Courbe d'XP** : l'XP demandée pour passer au niveau suivant suit la formule ci-dessous (à ajuster en test).

```latex
\text{XP}(n) = 25 \times n^{1{,}5}
```

Exemples : niveau 10 → environ 790 XP, niveau 50 → environ 8 800 XP (détail dans l'onglet Économie V1). Les premiers niveaux passent vite pour accrocher le joueur, puis la progression ralentit.

**Paliers** : tous les 5 niveaux, une récompense visible (nouvelle recette de base, titre, effet sur l'outil). Tous les 25 niveaux, un gros palier (nouvelle zone ou nouvel établi).

## Système de rareté

Chaque craft tire une rareté au hasard parmi 6 niveaux. Le niveau du métier augmente surtout les chances des raretés hautes : un Forgeron niveau 50 a environ 1,6 % de chance de sortir un Mythique, contre 0,1 % au départ.

**Chances de base** : Commun 60 %, Peu commun 25 %, Rare 10 %, Épique 4 %, Légendaire 0,9 %, Mythique 0,1 %.

**Formule de chance** : on calcule un multiplicateur à partir du niveau, puis on multiplie le poids de chaque rareté par ce multiplicateur puissance l'indice de la rareté (Commun = 0, Mythique = 5). On normalise ensuite pour retomber sur 100 %.

```latex
\text{chance} = 1 + 0{,}02 \times \text{niveau} \qquad \text{poids}_i = \text{base}_i \times \text{chance}^{\,i}
```

| Niveau du métier | Commun | Peu commun | Rare | Épique | Légendaire | Mythique |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 59,3 % | 25,2 % | 10,3 % | 4,2 % | 1,0 % | 0,1 % |
| 25 | 43,2 % | 27,0 % | 16,2 % | 9,7 % | 3,3 % | 0,6 % |
| 50 | 30,1 % | 25,1 % | 20,0 % | 16,0 % | 7,2 % | 1,6 % |
| 100 | 14,0 % | 17,4 % | 20,9 % | 25,1 % | 17,0 % | 5,7 % |

**Autres bonus qui s'ajoutent au multiplicateur** : ressource Pure ou Ancienne utilisée dans le craft, potion de chance, bijou équipé, événement serveur. Ils s'additionnent au multiplicateur avant le tirage, avec un plafond pour garder le Mythique rare.

La rareté change les stats de l'objet (environ +20 % par niveau de rareté), sa couleur, son effet visuel et son prix de vente.

## Recettes cachées

Une partie des recettes n'est montrée nulle part : le joueur doit les trouver en expérimentant à l'établi ou en suivant des indices. C'est le cœur de l'identité du jeu.

**L'établi à 3 emplacements**

1. Le joueur pose jusqu'à 3 objets dans l'établi, dans n'importe quel ordre.
2. Le serveur compare la combinaison aux recettes connues.
3. Si elle correspond, l'objet est crafté et la recette s'ajoute à son livre de recettes.
4. Sinon, le joueur récupère des « débris » (utiles pour des recettes plus tard) et un peu d'XP. Une partie des ressources est rendue, pour que l'échec ne soit pas frustrant.

**Types de recettes**

- **Connues** : visibles dès le départ dans le livre (environ 2/3 de la V1)
- **Cachées** : silhouette « ??? » dans le livre, à découvrir (environ 1/3)
- **Secrètes** : pas même de silhouette, réservées aux joueurs avancés et aux événements

**Indices pour guider sans tout donner**

- Fragments de parchemin trouvés en minant, qui révèlent un ingrédient
- PNJ qui donnent des rumeurs (« on dit que le rubis aime la chaleur de l'obsidienne… »)
- Parchemins d'indice achetables avec la monnaie du jeu
- Un ingrédient correct dans une combinaison ratée fait briller l'établi (« tu es proche »)

- Journal des expériences dans le livre : chaque essai raté est noté, et ceux qui ont fait briller l'établi sont mis en avant. Un essai cesse de briller quand le secret qu'il frôlait est trouvé.

**Prestige de la découverte**

- Annonce sur tout le serveur pour la première découverte : « Romain a découvert la Lame de Magma ! »
- Classement global des découvreurs, et nom du premier découvreur affiché dans le livre
- Compteur « 47/150 recettes découvertes » et récompenses à certains paliers

### Ce que rapporte un secret

- **Un bonus à vie par page** : +2 % de puissance de récolte et +0,01 de chance, avec des paliers et un titre à 1, 3, 6 et 10 pages.
- **Un pouvoir unique par objet caché**, qu'aucun autre objet ne possède (`src/serverstorage/Equipment.luau`).
- **La rotonde des secrets** : 10 socles autour de la Grande Enclume, avec une silhouette pour chaque objet manquant.
- **Le premier découvreur mondial** de chaque recette est gravé sur le socle, visible par tous, et reçoit le titre « Pioneer ».

## Traits des objets

En plus de sa rareté, chaque objet forgé reçoit des traits tirés au hasard : deux objets de même nom ne sont jamais tout à fait identiques, ce qui donne envie de recrafter et d'échanger.

- **Nombre de traits** : 0 pour un Commun, jusqu'à 3 pour un Mythique
- **Exemples** : Brûlant (dégâts de feu), Léger (vitesse d'attaque), Chanceux (bonus de rareté en récolte), Solide (durabilité), Prospère (plus de pièces à la vente)
- **Traits d'outils** : sur une pioche, les traits améliorent la récolte (vitesse, chance de nœud Ancien). La forge nourrit donc aussi la récolte.
- **Traits liés aux ressources** : certaines ressources forcent ou favorisent un trait (le rubis favorise Brûlant), ce qui pousse à explorer les combinaisons
- **Traits ultra-rares** : quelques traits à très faible chance (par exemple « Divin ») qui deviennent des objets de prestige et de trade

Les traits se retirent au sort à l'enclume (onglet REFORGE), contre des pièces et des débris.

Un objet peut être recyclé en débris ou en ressources, pour que les crafts ratés gardent un peu de valeur.

## Social et rétention

Le jeu doit donner envie de revenir chaque jour et de montrer ses objets aux autres.

**Social**

- **Badges Roblox** (`Config/Badges`, donnés par `AchievementService`) : First Spark (premier objet forgé), A Lost Page (première recette cachée), Deep Miner (Mine profonde ouverte), Into the Dark (étage 5 des Profondeurs), MYTHIC! et Legendary Smith (premier objet de cette rareté), Loyal Apprentice (7 jours de cadeau de suite), Keeper of the Great Anvil (les 10 recettes cachées). Publics : ni leur nom, ni leur image ne montre une recette cachée
- **Jouer entre amis** : bouton INVITE du HUD, et +10 % d'XP par ami présent sur le serveur (30 % au plus), pour chacun d'eux. Le bonus ne touche jamais la chance, dont les valeurs affichées doivent rester exactes
- **Échanges** entre joueurs (ressources, objets, avec une fenêtre de confirmation des deux côtés)
- **Vitrine** : chaque joueur a un présentoir dans le hub où il expose ses meilleurs objets, visible par tout le serveur
- **Annonces serveur** pour les crafts Légendaires, Mythiques et les premières découvertes
- **Classements** : niveau de métier, recettes découvertes, objet le plus rare
- **Nœuds Anciens partagés** qui créent des petites courses entre joueurs

**Rétention**

- **Récompense quotidienne** qui grandit avec les jours consécutifs
- **Quêtes du jour** simples (« forge 3 objets Rares », « mine 50 fers »)
- **Production hors ligne** : un petit four ou une mine automatique qui accumule des ressources pendant l'absence
- **Événements limités** (Noël, Halloween) avec ressources et recettes saisonnières
- **Mises à jour régulières** (nouvelle zone, nouvelles recettes) toutes les 2 à 4 semaines

## Monétisation

**Règles Roblox sur le hasard payant** : la potion de chance vendue en Robux modifie un tirage. Le jeu doit donc afficher les chances exactes avant l'achat (fenêtre LUCK) et ne pas la vendre aux joueurs restreints (`PolicyService`). Ils peuvent toujours gagner des potions en jouant. Tout futur achat lié au hasard doit suivre la même règle (`random = true` dans `Config/Monetization`).

**Boutique Robux** (fenêtre LUCKY SHOP, bouton SHOP du HUD et du magasin général) : une étagère qui défile de côté, une carte par article. Les cartes convainquent avec de vrais chiffres (course d'XP, chances du joueur avec et sans potion), sans fausse promotion ni faux compte à rebours. Le prix affiché vient toujours de Roblox. Pour ajouter un article : le créer sur le Creator Hub, puis `Config/Monetization` (id, effet), puis `Config/LuckyShop` (sa carte).

Les achats font gagner du temps et du confort, sans bloquer le contenu : un joueur gratuit doit pouvoir tout découvrir, juste plus lentement.

| Type | Offre | Effet |
| --- | --- | --- |
| Gamepass | XP de métier ×2 | Double l'XP gagnée dans tous les métiers |
| Gamepass | Auto-récolte | Mine automatiquement le nœud le plus proche |
| Gamepass | Grand sac | Taille du sac ×2, agrandissements en pièces et pages retrouvées compris |
| Gamepass | Établi supplémentaire | Deux crafts en même temps |
| Dev product | Potion de chance | +0,25 de chance pendant 15 minutes |
| Dev product | Parchemin d'indice | Révèle un ingrédient d'une recette cachée |
| Dev product | Boost serveur | +0,25 de chance pour tout le serveur pendant 10 minutes, cumulable avec les potions ; un nouvel achat prolonge la durée |
| Dev product | Fiole d'huile | Rallume la lanterne dans les Profondeurs, une fois par expédition (règles dans la section Les Profondeurs) |
| Événement | Objets limités | Cosmétiques et recettes saisonnières |

Le boost serveur est un bon levier social : l'acheteur est annoncé et remercié par tout le serveur. Les bonus sont additifs : un vrai ×2 ferait monter le Mythique vers 3 %, trop courant pour rester un événement. Les prix en Robux seront fixés après les premiers tests, en regardant les jeux comparables.

## Architecture technique

Le serveur décide de tout ce qui a de la valeur (tirages, recettes, inventaire) ; le client ne fait qu'afficher et envoyer des demandes.

**Règles de base**

- **Tirages au sort côté serveur uniquement**, sinon les exploiteurs se donneront des Mythiques
- Le client envoie seulement les 3 objets posés dans l'établi ; le serveur vérifie qu'il les possède, puis cherche la recette
- Les recettes cachées ne sont jamais envoyées au client tant qu'elles ne sont pas découvertes
- Les RemoteEvents vérifient la distance, le délai entre deux actions et les quantités
- Toutes les données d'équilibrage (zones, raretés, recettes, prix) sont dans des ModuleScripts de config, séparés de la logique

**Organisation proposée**

```text
ServerScriptService/
  Services/
    DataService         -- sauvegarde du profil (ProfileService ou équivalent)
    HarvestService      -- nœuds, récolte, nœuds Purs et Anciens
    CraftService        -- établi, recettes, tirage de rareté et de traits
    ProgressionService  -- XP, niveaux, paliers
    TradeService        -- échanges entre joueurs
    MonetizationService -- gamepasses et dev products
ServerStorage/
  Recipes               -- toutes les recettes (jamais envoyées au client)
ReplicatedStorage/
  Config/
    Zones, Resources, Rarities, Traits, Professions
  Shared/
    RarityRoll          -- formule de chance (testée à part)
  Remotes/
StarterPlayerScripts/
  Controllers/
    UIController, CraftController, HarvestController
```

**Données sauvegardées par joueur** : pièces, inventaire (objets avec rareté et traits), niveaux et XP par métier, recettes découvertes, zones débloquées, série de connexion.

**Données globales** : premières découvertes et classements, via les OrderedDataStores et MemoryStore pour les annonces entre serveurs. Le client ne reçoit que les recettes déjà découvertes par le joueur.

## Périmètre de la V1 et feuille de route

La V1 doit être petite mais complète : on publie vite, on mesure la rétention, puis on ajoute du contenu par mises à jour.

**Contenu de la V1**

- [ ] 2 zones : Prairie et Mine profonde
- [ ] 2 métiers : Mineur et Forgeron
- [ ] Environ 30 recettes, dont 10 cachées (31 avec la lanterne du mineur)
- [ ] Les 6 raretés et les traits de base
- [ ] Nœuds Purs et Anciens
- [ ] Livre de recettes et annonces de découverte
- [ ] Sauvegarde du profil
- [ ] Récompense quotidienne
- [ ] 1 gamepass (XP ×2) et 1 dev product (potion de chance)
- [ ] Interface pensée pour le mobile

**Feuille de route**

1. **V1** : la boucle principale jouable et publiée
2. **V1.x** : équilibrage selon les retours, corrections, vitrine des joueurs
3. **V2** : zone Volcan, Bûcheron et Joaillier, échanges entre joueurs, classements
4. **V3** : Grotte de cristal, Alchimiste, premier événement saisonnier
5. **Ensuite** : Abysses, recettes secrètes, nouvelles zones toutes les quelques semaines

**Indicateurs à suivre après la sortie** : rétention à J1 et J7, durée moyenne de session, part de joueurs qui découvrent au moins une recette cachée, taux de conversion des achats.

Liste détaillée des recettes de la V1 : Recettes V1
