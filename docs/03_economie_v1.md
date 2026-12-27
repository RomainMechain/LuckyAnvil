# Économie V1

Objectif : ouvrir la Mine profonde en moins d'une heure de jeu, et finir le contenu de la V1 (Forgeron niveau 22) en 3 à 4 heures, plus la chasse aux Éclats anciens. Tous les chiffres sont des valeurs de départ, à ajuster après les premiers tests.

## Courbe d'XP

La courbe passe à 25 × n^1,5 (au lieu de 100 × n^1,5) : avec 100, il fallait plus de 11 000 XP pour le niveau 10, soit plusieurs heures avant d'ouvrir la Mine.

```latex
\text{XP pour passer du niveau } n \text{ au niveau } n+1 = 25 \times n^{1{,}5}
```

| Niveau atteint | XP pour le niveau suivant | XP cumulée | Temps de jeu visé | Ce qui se débloque |
| --- | --- | --- | --- | --- |
| 5 | 280 | 426 | \~8 min | Premières armes en cuivre |
| 10 | 791 | 2 776 | \~55 min | Mine profonde, objets en fer |
| 15 | 1 452 | 8 000 | \~1 h 20 | Argent, recettes cachées du milieu |
| 20 | 2 236 | 16 784 | \~2 h 10 | Épée de quartz, fin des recettes connues |
| 25 | 3 125 | 29 702 | \~3 h 15 | Au-delà du contenu V1 (prépare la V2) |

Les temps visés supposent un joueur qui récolte et crafte en continu, avec 40 % de temps en plus pour se déplacer, gérer l'inventaire et vendre. Mineur et Forgeron montent à peu près au même rythme, puisque chaque ressource récoltée finit dans un craft.

## XP gagnée

Chaque ressource a une valeur d'XP. Le Mineur la gagne en récoltant, et le Forgeron la regagne quand la ressource finit dans un objet : une seule règle fait avancer les deux métiers.

**Récolte (XP de Mineur)**

| Ressource | XP par nœud | Nœud Pur | Nœud Ancien |
| --- | --- | --- | --- |
| Bois, Pierre | 5 | ×2 | ×10 + Éclat ancien |
| Cuivre | 8 | ×2 | ×10 + Éclat ancien |
| Fer | 15 | ×2 | ×10 + Éclat ancien |
| Quartz | 20 | ×2 | ×10 + Éclat ancien |
| Argent | 25 | ×2 | ×10 + Éclat ancien |

**Temps pour casser un nœud** (sans viser le point faible, combo compris). Les premières récoltes sont longues exprès : chaque nouvelle pioche doit se sentir.

| Nœud | PV | Unités | Mains nues | Pierre | Cuivre | Fer | Argent | Ancienne |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Bois, Pierre | 24 | 1 | 7 s | 4 s | 2,5 s | 1,4 s | 0,9 s | 0,5 s |
| Cuivre | 46 | 2 | 12 s | 6,5 s | 4,5 s | 2,8 s | 1,4 s | 0,9 s |
| Fer | 95 | 2 | - | - | 8,5 s | 5 s | 3 s | 2 s |
| Quartz | 125 | 2 | - | - | 11 s | 6,5 s | 4 s | 2,5 s |
| Argent | 155 | 2 | - | - | 13 s | 8 s | 4,7 s | 3 s |

Comme les nœuds sont longs à casser, l'XP de Mineur du premier tableau est multipliée par 1,5 (`Economy.Harvest.NodeXpMult`) et le cuivre donne 2 unités.

**Cœur caché** : quand un nœud normal passe sous la moitié de ses PV, il a 6 % de chances de se révéler Pur et 0,4 % Ancien (multipliées par l'équipement). Finir un nœud commencé garde donc toujours un peu de suspense.

**Nuits d'étoiles filantes** : une nuit sur deux, les chances de nœuds Purs sont ×3 pour tout le serveur (`Config/World`).

La rareté de l'outil ajoute +20 % de dégâts par rang et le point faible +50 % sur le coup. Un nœud cassé à plusieurs récompense chaque joueur qui a fait au moins 20 % des dégâts.

**Entre amis** : chaque ami présent sur le serveur ajoute 10 % à toute l'XP gagnée en jouant, 30 % au plus (`Economy.Friends`). Se cumule avec le gamepass 2× XP.

**Craft (XP de Forgeron)**

- **Objet final** : somme de l'XP des ressources brutes qu'il contient × bonus de rareté
- **Bonus de rareté** : Commun ×1, Peu commun ×1,5, Rare ×2, Épique ×3, Légendaire ×5, Mythique ×10
- **Intermédiaire** (lingot, manche, quartz taillé, acier léger) : la moitié de l'XP de ses ressources
- **Combinaison ratée** : 5 XP
- **Première découverte d'une recette cachée** : 200 + 25 × niveau requis (par exemple 700 XP pour l'Épée de quartz)

Exemple : une Épée en cuivre contient 6 cuivres et 5 bois, soit 73 XP en Commun et 146 XP si elle sort Rare.

## Pièces et prix de vente

La monnaie du jeu s'appelle les pièces. Un objet se vend 1,5 fois la valeur de ses ressources, multipliée par sa rareté : crafter rapporte toujours plus que vendre les ressources brutes.

**Valeur des ressources** : Bois 1, Pierre 1, Cuivre 3, Fer 8, Quartz 12, Argent 20, Débris 0,5, Éclat ancien 500.

**Multiplicateur de rareté** : Commun ×1, Peu commun ×1,5, Rare ×2,5, Épique ×5, Légendaire ×15, Mythique ×50. Les objets issus de recettes cachées valent ×2 en plus.

| Objet | Commun | Rare | Épique | Légendaire | Mythique |
| --- | --- | --- | --- | --- | --- |
| Épée en cuivre | 34 | 86 | 172 | 518 | 1 725 |
| Pioche en fer | 117 | 292 | 585 | 1 755 | 5 850 |
| Épée en argent | 188 | 469 | 938 | 2 812 | 9 375 |
| Épée de quartz (cachée) | 342 | 855 | 1 710 | 5 130 | 17 100 |

**Revenu estimé** : environ 1 800 pièces par heure dans la Prairie et 10 000 par heure dans la Mine profonde, en vendant tout ce qui est crafté. Un seul Mythique vaut donc une à deux heures de jeu : c'est ce qui rend le tirage excitant.

## Dépenses en pièces

Les pièces doivent toujours avoir un usage, sinon elles perdent leur intérêt. Les premiers achats tombent en 5 à 15 minutes, les plus chers demandent plusieurs heures dans la Mine.

| Achat | Prix | Effet |
| --- | --- | --- |
| Sac +10 places (niveau 1) | 200 | Plus de ressources avant de vendre |
| Sac +10 places (niveau 2) | 1 000 |  |
| Sac +10 places (niveau 3) | 5 000 |  |
| Parchemin d'indice | 300, puis +300 à chaque achat | Révèle un ingrédient d'une recette cachée |
| Potion de chance mineure | 400 | Chance de rareté ×1,25 pendant 10 min |
| Établi amélioré | 2 500 | Craft deux fois plus rapide |
| Emplacement de vitrine en plus | 1 500 | Exposer un objet de plus dans le hub |
| Cosmétiques de forge (effets d'étincelles, couleurs) | 3 000 à 15 000 | Purement visuel, pour les joueurs avancés |

La potion de chance mineure (en pièces) est plus faible et plus courte que la potion vendue en Robux (+0,25 de chance pendant 15 min) : le joueur gratuit goûte à l'effet, le joueur payant a la meilleure version.

## Récompense quotidienne

La série dure 7 jours. Le 2e jour est le plus fort, pour donner une vraie raison de revenir dès le lendemain. Si le joueur rate un jour, la série repart au jour 1.

| Jour | Récompense |
| --- | --- |
| 1 | 150 pièces |
| 2 | **Pioche porte-bonheur** : exclusive, Épique garantie |
| 3 | 2 parchemins d'indice |
| 4 | 750 pièces |
| 5 | 2 potions de chance mineures |
| 6 | 1 potion de chance |
| 7 | 2 Éclats anciens et 1 000 pièces |

Après le jour 7, la série recommence, et un badge « Fidèle » s'affiche dans la vitrine du joueur (pas encore codé). Un joueur qui a déjà la pioche reçoit 1 000 pièces à la place.

## Défis du jour

Trois tâches par joueur, renouvelées à minuit UTC : une de récolte, une de forge, une au village (`Config/Challenges`). Elles sont tirées selon le niveau de Mineur, pour ne jamais demander l'impossible.

- **Chaque tâche** : 40 pièces + 6 par niveau (le plus haut des deux métiers)
- **Coffre, quand les trois sont finies** : 120 pièces + 12 par niveau, 1 potion de chance mineure, 6 Débris, et 25 % de chances d'un parchemin d'indice

## Les Profondeurs

Toutes les valeurs sont dans `Config/Depths` et sont provisoires, à ajuster avec les mesures `Expedition` et `ExpeditionSeconds`.

| Réglage | Valeur |
| --- | --- |
| Lanterne normale | 240 s au premier étage ; Pure ×1,2 ; Ancienne ×1,5 |
| Consommation | +12 % par étage |
| Coup du gardien ou rocher reçu | −12 % d'huile |
| Gardien vaincu, coffre ouvert | +20 % et +15 % d'huile |
| Minerai | cuivre (étages 1 et 2), fer, quartz et cuivre (3 à 5), argent, quartz et fer (6 et plus) |
| Unités par nœud | +1 à partir de l'étage 4, +2 à partir de l'étage 8 |
| Nœuds Purs, Anciens | chance × (1 + 0,4 × étage), × (1 + 0,5 × étage) |
| PV du gardien | 90 + 45 × étage |
| Butin du gardien | 6 à 8 minerais dont 3 Purs, 40 + 10 × étage XP, Éclat ancien dans 5 % + 2 % par étage des cas |
| Coffre | 4 + étage minerais, 25 + 15 × étage pièces ; moitié si c'était un piège |
| Mystère | 45 % trésor, 30 % fresque, 25 % piège |
| Ouverture des portes | 3 nœuds cassés (salle « filon ») |
| Record | 25 × étage pièces pour chaque étage jamais atteint |
| Lanterne éteinte | la moitié du butin est gardée, arrondie en faveur du joueur |

Les nœuds des Profondeurs donnent l'XP de Mineur habituelle et comptent pour les quêtes et les défis. Ils ignorent la condition d'accès à la Mine profonde : un joueur de niveau 3 peut donc rapporter un peu de fer avant le niveau 10, mais les recettes en fer demandent toujours Forgeron 8.

## Forge : malchance, maîtrise et recyclage

- **Premier objet garanti** : le tout premier objet à rareté forgé par un joueur est au moins Rare (`Economy.Craft.FirstItemRarity`). L'enclume l'annonce avant de forger.
- **Chaleur de l'enclume** : chaque objet forgé sans atteindre Épique ajoute 0,01 de chance au suivant (0,20 au maximum). Un Épique ou mieux la remet à zéro.
- **Maîtrise** : la première fois qu'une recette sort dans une rareté, elle rapporte des pièces (5, 15, 40, 150, 600 puis 3 000 du Commun au Mythique).
- **Recyclage** : un objet rend la moitié de ses ingrédients directs, plus 2 Débris et 2 de plus par rang de rareté.
- **Reforge** : à l'enclume, les traits d'un objet se retirent au sort pour 40 pièces + 60 par rang de rareté, et 1 Débris + 1 par rang. Le nombre de traits ne change pas. Le joueur choisit ensuite entre les anciens et les nouveaux (le prix est payé dans les deux cas).
- **Cloche de rappel** : retour au village après 3 s sans bouger, toutes les 45 s.
