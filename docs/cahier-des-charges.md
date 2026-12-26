# Cahier des charges – Grassfield Desktop

**Direction produit et design : « Inspiré de macOS, résolument Grassfield »**

| | |
|---|---|
| **Version** | **2.0 — version finale** |
| **Date** | 1er décembre 2026 |
| **Auteur** | Propriétaire de Grassfield |
| **Statut** | Document directeur du chantier. Toutes les questions de direction sont tranchées (§ 13). |
| **Emplacement** | `docs/cahier-des-charges.md` |
| **Décision associée** | ADR-0068 (changement de direction) |
| **Documents compagnons** | `docs/design-system.md` (valeurs et composants, en anglais) · `ui/tokens/design-tokens.json` (les 184 jetons nouveaux ou modifiés) · `CLAUDE.md` (règles de travail, en anglais) |
| **Remplace** | la direction « parité macOS 27 » : ADR-0003 (D5 et méthode de mesure), ADR-0024 sauf ses arrondis, la règle du propriétaire du 28 octobre 2026 (ADR-0040) ; et la v1.1 de ce cahier |

### Changements depuis la v1.1

- **Décisions du 1er décembre 2026 (§ 13, Q-12 à Q-18)** :
  - les icônes d'app gardent la tuile en carré arrondi ;
  - la Vue d'ensemble garde sa disposition ;
  - le lexique Grassfield est adopté ;
  - le contrôle parental vient après la 1.0 ;
  - la palette v2 est retenue ;
  - la fenêtre active porte une ligne d'horizon (retirée le 12 décembre, Q-44) ;
  - les fichiers de règles et de design sont en anglais.
- **Décision du 9 décembre 2026 (§ 13, Q-19)** : la barre de menus reste transparente par défaut (§ 6.1).
- **Mises à jour du 26 décembre 2026** : deux règles suivent ce qui a été décidé et livré depuis. Le niveau Opaque est à 100 % (§ 5.2, Q-62 ; il était écrit à 0,97). « Quoi de neuf » est une alerte, son titre est en Inter gras (R-5.3.2, § 6.11 ; il était écrit en Fraunces).
- **Décisions des 24 et 26 décembre 2026 (§ 13)** : Q-61 à Q-65, Q-83 (Q-60 jusque-là) et Q-84 à Q-127, à confirmer.
- **Nouvelles règles** : R-0.5 et R-0.6 (documents, langue), R-4.1.8 (fenêtre active), R-4.2.8 (attention sans saut), R-4.8.5 (lexique), § 4.9 (icônes), § 5.5 (couleurs), R-7.7 (gestes), R-8.5 et R-8.6 (textes longs, sombre complet), § 6.9 à 6.12 (écrans ajoutés).
- **Valeurs chiffrées** : recette de la Brume, échelle typographique, mouvements, Dock et capsule. Elles sont dans `docs/design-system.md` et `design-tokens.json`.
- **Test D1a défini précisément** (§ 11) et déjà passé par les jetons livrés : 181 couleurs, aucune à moins de ΔE 9.
- **Corrections** : la v1.1 nommait « Vert Grassfield » `#26763F` alors que le dépôt utilisait `#195E3F` ; les deux sont remplacés par `#27723F` (Q-16). La spec de mouvement du 1er décembre gardait le rebond de lancement : il est retiré, comme le veut R-4.2.2.

---

## 0. Comment utiliser ce document

- **R-0.1** Ce document et l'ADR-0068 priment sur toute ADR antérieure qui vise la ressemblance avec macOS. Les autres ADR restent valides : sécurité, stabilité, architecture, empaquetage, coexistence avec Omarchy, i18n, accessibilité, performance.
- **R-0.2** Règle de délégation des agents et de l'intégrateur. L'ancienne règle « le plus proche de macOS 27 » est **abolie**. La nouvelle : *le plus proche de ce cahier des charges ; s'il ne dit rien, l'option la plus Grassfield qui garde l'habitude macOS*. Elle est écrite dans `CLAUDE.md`.
- **R-0.3** Toute pull request qui touche l'apparence cite les règles concernées (par exemple « R-4.2, R-5.4 ») et joint ses captures `just shot`, en clair et en sombre, à l'échelle 1 et 1,25.
- **R-0.4** Pour toute décision de design, on pose la question : « Est-ce familier dans l'habitude et différent dans la forme ? » Si la réponse est non, la proposition est refusée.
- **R-0.5** **Ordre des documents** :
  1. ce cahier ;
  2. l'ADR-0068 ;
  3. `docs/design-system.md` et `ui/tokens/tokens.json` ;
  4. les specs et les autres ADR ;
  5. les maquettes et le film, qui illustrent.

  En cas de désaccord, le document le plus bas est corrigé dans la même pull request.
- **R-0.6** **Langue** :
  - ce cahier reste en français ;
  - le code, les commentaires, les specs, les ADR, les messages de commit, `docs/design-system.md` et `CLAUDE.md` sont en anglais (décision Q-18) ;
  - les textes de l'interface sont écrits en anglais et traduits en français.

---

## 1. Identité : qui est Grassfield

Grassfield n'est pas défini par ce qu'il n'est pas. Son identité vient de son nom.

**Ancrage.** Les hauts plateaux des Grassfields, dans l'Ouest du Cameroun : des reliefs posés sur une même ligne, la brume du matin, l'herbe haute, la lumière qui la traverse. Le symbole « Deux reliefs » (choisi le 31 octobre 2026) en est déjà la traduction.

**Caractère** (repris du kit de marque) : **calme, clair, accueillant, précis**. La voix est faite de phrases courtes et de bénéfices concrets, en français comme en anglais.

**Éléments de marque** (palette v2, décision Q-16) :

| Élément | Valeur |
|---|---|
| Symbole | « Deux reliefs », `branding/icons/symbolic/grassfield-logo*.svg` (validation juridique en cours) |
| Couleurs principales | Vert Grassfield `#27723F`, Vert lumière `#52AE71`, Encre `#0C1A15`, Forêt `#173C2B`, Surface claire `#F4F7F2`, Terre `#9B4A35` |
| Couleurs d'appoint | Or `#E7C87A`, Ocre `#836431`, Sauge `#6E967C`, Lichen `#A9BDB1`, Ardoise `#3E5A73`, Lac `#2F5878` |
| Brume | teinte claire `#E8F1E6`, teinte sombre `#17221C` |
| Typographie | Inter (texte), Fraunces (titres) |
| Sons | palette originale : meadow, dewdrop, reed, lantern, ember, thistle (`branding/sounds/grassfield/`) |
| Icônes | jeu de glyphes Grassfield (`branding/icons/`), aucun asset Apple |

**Positionnement.** « La finition et la cohérence d'un Mac ; la puissance, la liberté et la modularité d'Arch et d'Omarchy ; un paysage qui lui est propre. »

**Règle d'or : familier dans les habitudes, différent dans la forme.**

- *Habitudes conservées* : barre de menus globale, Dock flottant centré en bas, contrôles de fenêtre en haut à gauche, recherche au clavier, raccourcis avec la touche Super (équivalent de ⌘), fenêtres flottantes par défaut, glisser-déposer, aperçu rapide d'un fichier avec la barre d'espace.
- *Formes propres à Grassfield* : contrôles de fenêtre, Dock, matériau, couleurs, typographie de titre, animations, sons, vocabulaire.

**Trois signatures**, visibles sur toute capture :
- la **Brume** ;
- la **ligne d'horizon**, sous les icônes du Dock (la ligne de la fenêtre active est retirée, Q-44) ;
- **Fraunces** pour les titres.

---

## 2. Objectifs principaux

1. Une sensation de **qualité premium** dès les premières secondes.
2. Rester **familier** pour qui vient de macOS, par les habitudes et non par l'apparence.
3. Une **identité visuelle et comportementale distinctive**, qui réduit le risque de trade dress et renforce la marque.
4. Tirer parti de Hyprland, Quickshell et Qt Quick : tiling discret, performance, modularité.
5. Rester **ouvert, modulaire et non dogmatique**.
6. **Sortir la 1.0 publique avec la nouvelle direction appliquée** et le test D1 réussi (§ 11).

---

## 3. Principes directeurs

| N° | Principe | Conséquence concrète |
|---|---|---|
| P-1 | **Cohérence avant tout** | Un seul design system (`Grassfield.Ui`, `docs/design-system.md`), des tokens stricts, aucun style ponctuel. |
| P-2 | **Inspiration ≠ copie** | On reprend une habitude, jamais une forme. Interdits : traffic lights, proportions mesurées sur macOS (sauf les arrondis, R-4.5.1), noms Apple. |
| P-3 | **Différence visible** | Quelqu'un doit pouvoir dire « ce n'est pas un Mac » en moins de 3 secondes (test D1). |
| P-4 | **Puissance discrète** | Tiling, bureaux nommés et densités sont accessibles sans charger l'interface. |
| P-5 | **L'utilisateur reste maître** | Préférences profondes, densités, Réduire les animations, niveau de Brume, forme du Dock, côté des contrôles. |
| P-6 | **Matériaux vivants** | La Brume a une présence (grain, teinte, liseré), ce n'est pas un simple flou. |
| P-7 | **Rien ne saute** | Tout apparaît une seule fois, à sa place (principe d'ADR-0040, conservé). |

---

## 4. Différenciation obligatoire (non négociable)

Pour chaque élément : l'état actuel du dépôt, puis la règle. Les valeurs sont dans `docs/design-system.md` (section indiquée entre crochets).

### 4.1 Contrôles de fenêtre [design § 12.3]

*Aujourd'hui* : trois pastilles de 14 pt espacées de 23 pt, en haut à gauche, rouge, jaune et vert (`#E83A52`, `#E6C619`, `#2DC47A`). Fichiers : `ui/Grassfield/Ui/WindowControls.qml`, `compositor/src/Titlebar.cpp`, tokens `window.light*`.

- **R-4.1.1** Pas de trio de pastilles rondes colorées, quels que soient la place et les couleurs.
- **R-4.1.2** Au repos, les contrôles sont **monochromes**. La couleur n'apparaît que pour l'état : survol, appui, fenêtre active ou inactive. Elle vient des tokens Grassfield.
- **R-4.1.3** Les contrôles forment **un seul groupe : la capsule**. C'est une capsule monochrome de 26 px, qui contient trois symboles visibles au repos : fermer (×), réduire (−) et agrandir (carré).
  - Fenêtre inactive : la capsule n'est plus qu'un contour, symboles estompés.
  - Survol : la capsule prend la teinte d'accent. Le bouton fermer passe en Terre `#9B4A35`, avec un symbole blanc (6,1:1).
  - Le survol (450 ms) ou un appui long sur « agrandir » ouvre le menu de disposition (R-4.1.4).
- **R-4.1.4** Le groupe propose les actions de tiling : moitiés, quarts, plein écran, flottant, envoyer vers un bureau. Le tiling devient ainsi découvrable (§ 7).
- **R-4.1.5** Côté de la barre de titre : **à gauche par défaut**, pour garder l'habitude Mac. Le côté droit est un réglage. La différence avec macOS repose sur la forme du groupe : elle doit se voir au premier coup d'œil.
- **R-4.1.6** Mêmes visuels et mêmes comportements dans les apps Grassfield et dans la barre de titre du plugin. Les équivalents clavier sont conservés : Super+W, Super+M, Super+Alt+F.
- **R-4.1.7** Les contrôles se distinguent sans la couleur, par la forme ou le symbole, et ont un nom accessible.
- **R-4.1.8** **La fenêtre active se reconnaît sans ligne** (décision Q-17, modifiée par Q-44) [design § 12.2] :
  - fenêtre active : l'ombre de fenêtre active, la sélection en accent, la capsule pleine et le titre en pleine encre ;
  - fenêtre inactive : une ombre réduite, une sélection grise, la capsule en contour et le titre atténué ;
  - aucune fenêtre ne porte de ligne en haut, ni dans les apps (`Grassfield.Ui`), ni dans les barres de titre du plugin (Q-44). La ligne d'horizon reste celle du Dock (§ 4.2).

### 4.2 Dock [design § 12.4]

*Aujourd'hui* : étagère flottante centrée en bas, en verre presque transparent ; grossissement en vague (`Magnify.js`) ; rebond au lancement et sauts d'attention ; effet « poof » au retrait ; piles en éventail ; point sous les apps ouvertes. Fichiers : `shell/dock/`, `docs/specs/dock.md`, tokens `dock.*`.

- **R-4.2.1** Pas de grossissement en vague, ni par défaut, ni en option. Au survol, l'icône affiche son nom et le nombre de ses fenêtres. Avec la Ligne d'horizon et en Plein air, un voile de Brume se lève derrière l'icône. Avec l'Étagère, l'icône se soulève de 3 px.
- **R-4.2.2** Pas de rebond au lancement. Le lancement est signalé par l'indicateur (R-4.2.4).
- **R-4.2.3** Pas d'effet « poof » ni de piles en éventail. Les dossiers du Dock s'ouvrent en panneau de Brume, en grille ou en liste.
- **R-4.2.4** L'indicateur d'app ouverte est un **trait dont la longueur dit le nombre de fenêtres**. Pas de point.
  - Une fenêtre : 25 % de la largeur de l'icône ; deux : 50 % ; trois ou plus : 70 %.
  - En lancement : trait pâle qui pulse.
  - Seulement des fenêtres réduites : trait pâle fixe.
  - Avec la Ligne d'horizon, le trait est un épaississement de la ligne elle-même.
  - En Plein air, le trait est posé seul sous l'icône, sans ligne ni étagère ; son encre reste celle qui tient 3:1 sur le fond d'écran (A2).
- **R-4.2.5** Le Dock sait sur quel bureau sont les fenêtres, et peut les filtrer ou les grouper par bureau.
- **R-4.2.6** **Silhouette** : le Dock reste **flottant et centré en bas**, mais avec une **forme originale**. Trois formes au choix dans Réglages › Bureau et Dock › Forme du Dock, appliquées en direct :
  - **Ligne d'horizon** (par défaut) : pas d'étagère ; les icônes reposent sur une ligne de 2 px qui s'épaissit à 4 px sous les apps ouvertes ;
  - **Étagère en Brume** : une étagère arrondie (rayon 24) en Brume, avec grain, liseré, traits et séparateur ;
  - **Plein air** (décision Q-58) : rien n'est dessiné sous les icônes, ni étagère ni ligne ; il reste les icônes, leurs traits sous les apps ouvertes, le séparateur et, au survol, le voile de Brume. Ce n'est pas un matériau : aucune transparence nouvelle, la Brume reste la seule matière translucide.
- **R-4.2.7** Conservés : vraie réduction vers le Dock, compteurs, barre de progression, glisser-déposer, masquage automatique, Dock à gauche ou à droite. **Un Dock sur chaque écran** par défaut ; un réglage garde un seul Dock qui suit l'écran actif (décision Q-21). L'**écran actif** est celui qui tient la fenêtre active ; sans fenêtre active, celui du pointeur. L'OSD, les bannières, Le Fil et la Recherche s'ouvrent sur l'écran actif (Q-22).
- **R-4.2.8** **L'attention ne fait pas sauter l'icône** : le voile pulse trois fois (période de 1,5 s), puis reste en plaque fixe jusqu'à ce que l'utilisateur réponde.

### 4.3 Réduction de fenêtre [design § 8]

*Aujourd'hui* : effet Genie (`compositor/src/GenieDraw.cpp`, `Minimize.cpp`).

- **R-4.3.1** Pas d'effet Genie. La fenêtre **se replie** : elle se plie en bande autour de son milieu (220 ms), puis rejoint son icône ou sa vignette (330 ms). La restauration joue le repli à l'envers (450 ms). Avec Réduire les animations, c'est un fondu de 100 ms au plus.

### 4.4 Matériau

*Aujourd'hui* : verre façon macOS 26 (teinte par surface, reflets spéculaires, bord sombre), avec réfraction prévue plus tard (ADR-0024 § 2.7).

- **R-4.4.1** Le matériau de Grassfield est la **Brume** (§ 5.2). Pas de réfraction, pas d'effet de lentille, pas de reflet spéculaire.
- **R-4.4.2** Le plan d'ADR-0024 § 2.7 (adopter la variante « glass » de Hyprland) est abandonné.

### 4.5 Proportions

- **R-4.5.1** **Les arrondis suivent macOS 27** (décision Q-11). Les tokens `radius.*` gardent leurs valeurs :
  - fenêtres et feuilles : 16,7 pt (Hyprland `rounding = 17`, `rounding_power = 2.6`), un seul rayon de fenêtre partout ;
  - menus et groupes : 12, surlignage des menus : 7 ;
  - contrôles : 6 ;
  - pop-overs, panneaux et bannières : 18 ;
  - Dock : 24 ;
  - alertes et champ de recherche : 26.

  Leur champ `source` cite cette décision, et non plus une mesure macOS (R-5.1.2).
- **R-4.5.2** Les espacements, hauteurs de barres, ombres et barres latérales viennent de l'échelle Grassfield (`docs/design-system.md` § 3 et § 7), pas de captures macOS.

### 4.6 Typographie

*Aujourd'hui* : Inter, choisie pour ses « métriques proches de SF Pro ». fontconfig remplace par Inter les noms Apple (`SF Pro`, `-apple-system`, `BlinkMacSystemFont`, `.AppleSystemUIFont`).

- **R-4.6.1** **Inter reste la police du texte.** **Fraunces** (licence OFL) s'ajoute pour les titres (§ 5.3).
- **R-4.6.2** Les alias fontconfig portant des noms Apple sont retirés. Les pages web qui demandent ces noms retombent sur `system-ui`, puis sur Inter, par les règles génériques ; c'est à vérifier avec `tests/shell/fontconfig_session.sh`.
- **R-4.6.3** Jamais de SF Pro, de SF Symbols, ni de clone de l'un ou l'autre.

### 4.7 Sons et retours

- **R-4.7.1** Aucun son Apple. La palette Grassfield couvre :
  - les alertes : meadow par défaut, dewdrop, reed, lantern, ember, thistle ;
  - les événements : capture d'écran, vider la corbeille, retrait du Dock, branchement secteur, volume.

  Les gestes (pousse, repli, Vue d'ensemble) sont silencieux.

### 4.8 Nommage

- **R-4.8.1** Aucun nom Apple dans l'interface (déjà respecté, vérifié par `tests/ci/ui_names.py`).
- **R-4.8.2** Stages devient **Plateaux** en français et **Plateaus** en anglais.
- **R-4.8.3** Les nouveaux identifiants internes n'utilisent pas de noms Apple. Un ancien identifiant est renommé quand son module est retravaillé.
- **R-4.8.4** Les commentaires de code ne justifient plus une valeur par « comme macOS ». Ils citent une règle de ce document ou une ADR.
- **R-4.8.5** **Lexique Grassfield** (décision Q-14). Les termes du français d'Apple sont remplacés :

| Terme d'Apple | Grassfield FR | Grassfield EN |
|---|---|---|
| Coup d'œil | Regard | Glance |
| Lire les informations | Afficher la fiche | Show Card |
| Forcer à quitter (menu, bouton) | Arrêter une app…, Arrêter | Stop an App…, Stop |
| À propos de cet ordinateur | À propos de Grassfield | About Grassfield |
| Centre de notifications | Le Fil | The Feed |
| Ne pas déranger, Concentration | Calme (un seul mode, Q-42) | Calm |
| Trousseau | Coffre | Vault |
| Moniteur d'activité | Activité | Activity |
| Aperçu (l'app) | Visionneuse | Viewer |
| Éléments récents | Récents | Recents |
| Placer dans la corbeille | Mettre à la corbeille | Move to Trash |
| Ranger (le bureau) | Aligner | Align |
| Alias | Lien | Link |
| Pastille | Compteur | Counter |
| Recopie vidéo | Écrans en miroir | Mirror Displays |
| Mise à jour logicielle | Mises à jour | Updates |

Les noms propres sont : Brume / Mist, Ligne d'horizon / Horizon Line, Étagère en Brume / Mist Shelf, Plein air / Open Air, Capsule, Plateaux / Plateaus, Vue d'ensemble / Overview, Bureaux nommés / Named Desktops, Recherche / Search, Pousse / Sprout, Repli / Fold. Les termes génériques (Fichier, Édition, Présentation, Fenêtre, Aide, Favoris, Étiquettes) ne changent pas.

### 4.9 Icônes [design § 10]

- **R-4.9.1** Les icônes d'app gardent une **tuile en carré arrondi** (décision Q-12), dessinée par Grassfield : une seule lumière venue du haut, deux plans de Brume sur un fond de la palette (§ 5.5), un glyphe sur la grille Grassfield. Pas de réfraction en verre, aucun dessin ni symbole Apple.
- **R-4.9.2** Les symboles suivent une grille de 24 unités, un trait de 1,75 à 24 px (deux graisses : 1,75 et 2,25), des terminaisons rondes. Chaque symbole est dessiné une fois et réutilisé partout. `tests/ci/icon_strokes.py`, qui fixe aujourd'hui des graisses tirées de macOS, est recalculé sur cette échelle au lot 4.
- **R-4.9.3** Les glyphes sont monochromes (couleur du texte ou accent). Sur une tuile, le glyphe blanc tient 3:1 aux deux bouts de son dégradé.

---

## 5. Design system : fondations

### 5.1 Tokens (source unique de vérité)

*Existant, conservé* : `ui/tokens/tokens.json`, généré en `Tokens.qml` (et en en-têtes C++) par `ui/tools/gen-tokens.py`, avec `--check`. Thèmes GTK générés par `gen-gtk-themes.py`. Chaque token a un champ `source`.

- **R-5.1.1** Aucune valeur en dur dans les composants (`just check-literals`).
- **R-5.1.2** **Provenance** : le champ `source` d'un token nouveau ou modifié cite une décision Grassfield (ce document, `docs/design-system.md`, l'ADR-0068 ou une ADR ultérieure). Il ne cite jamais une mesure macOS. Un test vérifie que le nombre de tokens dont la source cite macOS ne fait que baisser, jusqu'à zéro pour les surfaces de la 1.0.
- **R-5.1.3** **Échelles communes** : espacements, rayons, durées, élévations et tailles de texte sont définis une fois, en primitives. Les tokens de composants y renvoient.
- **R-5.1.4** Catégories obligatoires : couleurs (clair, sombre, accents), espacements, rayons, élévations et ombres, Brume (`mist.*`), durées et courbes d'animation, typographie, densité.
- **R-5.1.5** **Les 184 jetons de `ui/tokens/design-tokens.json` sont fusionnés au lot 1**, avec `scripts/dev/apply-design-tokens.py`.
  - 117 sont nouveaux : `mist.*`, `window.capsule*`, `dock.*`, `typography.heading*`, `motion.sprout*` et `motion.fold*`, `density.*`, `color.brand.*`.
  - 67 sont modifiés : la palette v2 et les 39 couleurs déplacées pour D1a.

  Ils ont été vérifiés sur le dépôt (§ 11).

### 5.2 Matériau signature : la Brume des hauts plateaux [design § 4]

Image directrice : la brume du matin sur les plateaux, qui adoucit ce qui est derrière sans le déformer.

| Caractéristique | Règle |
|---|---|
| Teinte | Végétale, jamais un gris neutre : `#E8F1E6` en clair, `#17221C` en sombre. |
| Diffusion | Flou de 28 px (18 px en Brume légère), saturation 1,15. Le fond se devine sans se lire. |
| Grain | Bruit fractal statique, en tuile de 140 px, fixé à l'écran : il ne bouge jamais avec le contenu. Force d'environ 2 %. C'est le trait qui rend la Brume reconnaissable ; il coûte une texture, pas un calcul par image. |
| Liseré | Une arête claire d'un pixel en haut de la surface (blanc à 65 % en clair, 7 % en sombre), comme une rosée. |
| Bord | Un pixel mat : Forêt à 14 % en clair, blanc à 10 % en sombre. Pas de reflet spéculaire. |
| Profondeur | « Deux reliefs » : un plan proche plus dense et un plan lointain plus léger (par exemple un panneau et sa barre). |
| Par surface | Une densité par classe : barre 0,66, Dock 0,60, barre latérale 0,72, panneau 0,80, menu 0,86, notification 0,84, overlay 0,55, verrouillage 0,38 (valeurs du clair ; le sombre est dans `mist.class*`). La teinte adaptative au fond d'écran et le réglage de transparence de l'ADR-0024 sont conservés. |
| Niveaux | **Opaque** (= Réduire la transparence, 100 % opaque, sans flou ni grain, Q-62), **Brume** (par défaut), **Brume légère** (densités × 0,78, flou de 18 px), au choix dans Réglages › Apparence › Matériau. |
| Contraste | Le test A2 s'applique à chaque niveau : 4,5:1 pour le texte, 3:1 pour les glyphes. Avec Augmenter le contraste, le grain est retiré, la densité augmente de 0,12 et le bord double. |
| Performance | Profils Complet (3 passes de flou), Équilibré (2), Réduit (sans flou, teinte et grain gardés), mesurés par P3. Budget du grain : moins d'1 ms par image en 2560 × 1600. |

- **R-5.2.1** La Brume est la seule matière translucide du système. Ses tokens sont dans l'espace de noms `mist.*`.
- **R-5.2.2** Un prototype est mesuré (P3 et A2) sur une surface avant d'être généralisé.

### 5.3 Typographie [design § 5]

- **R-5.3.1** **Texte** : Inter (Inter Display à partir de 20 px quand aucun titre ne s'applique), avec le réglage d'approche dynamique existant.
- **R-5.3.2** **Titres** : **Fraunces**. Elle sert pour :
  - l'horloge et l'écran de verrouillage ;
  - les titres de pages (Réglages, Store, À propos) ;
  - le premier démarrage ;
  - la marque.

  Elle n'est jamais utilisée pour le texte courant, les menus, les contrôles, les tableaux, les alertes (« Quoi de neuf » en est une, § 6.11), la Recherche ou la barre de menus.
- **R-5.3.3** Points à vérifier au lot 1 :
  - licence OFL ;
  - police variable de préférence ;
  - français complet (accents, guillemets « », espaces fines) ;
  - chiffres tabulaires pour l'horloge ;
  - disponibilité dans les dépôts Arch, ou empaquetage par Grassfield en respectant la clause Reserved Font Name.
- **R-5.3.4** Les axes de Fraunces sont fixés en tokens : graisse 500, douceur 50, « wonky » désactivé, taille optique qui suit la taille. Si les chiffres tabulaires manquent, l'horloge utilise des chiffres à chasse fixe gérés par le composant, sans changer de police.
- **R-5.3.5** Hiérarchie :

| Rôle | Police | Taille / graisse |
|---|---|---|
| Grand titre | Fraunces | 44 / 500 |
| Titre de page | Fraunces | 34 / 500 |
| Petit titre | Fraunces | 26 / 500 |
| Horloge | Fraunces | 96 / 400 |
| Titre de fenêtre | Inter | 15 / 600 |
| En-tête | Inter | 13 / 600 |
| Texte, menus | Inter | 13 / 400 |
| Appel | Inter | 12 / 400 |
| Légende | Inter | 11 / 400 |

### 5.4 Densités

- **R-5.4.1** Trois densités : **Confort** (1, par défaut), **Compacte** (0,875), **Dense** (0,75).
- **R-5.4.2** Mécanisme : un multiplicateur appliqué aux tokens marqués `density` (espacements, hauteurs de lignes et de barres, tailles d'icônes), sur le modèle des tokens marqués `textScale`. Pas de variantes de composants.
- **R-5.4.3** Les cibles de clic restent d'au moins 24 px en Dense.

### 5.5 Couleurs [design § 2]

- **R-5.5.1** **Palette v2** (décision Q-16) : les couleurs du § 1. Accent clair `#27723F` (texte blanc 5,9:1), accent sombre `#52AE71` (texte `#06240F` 6:1). Elle remplace `#195E3F` (choix du 30 octobre) et `#26763F` (maquettes).
- **R-5.5.2** Le fond des fenêtres, les barres latérales, les groupes et les champs deviennent **végétaux** (par exemple `#FBFCFA`, `#EEF3ED`, `#F3F6F2`), comme la Brume. Les couleurs de texte gardent leurs valeurs testées : la couleur de l'accent sur la Brume est mélangée à celle du texte, et un texte teinté de vert décalait la teinte des accents chauds.
- **R-5.5.3** Toute couleur, nouvelle ou modifiée, passe D1a et A2 (§ 11). On la trouve par la méthode du plus petit déplacement : même luminance, même teinte (`docs/design-system.md` § 2.4).
- **R-5.5.4** Le sélecteur d'accent garde ses huit choix. Leurs valeurs sont déplacées là où D1a l'exige ; l'accent par défaut est le vert Grassfield.

---

## 6. Composants clés

Pour chaque composant : ce qui est construit et conservé, puis ce qui change. Les gabarits sont dans `docs/design-system.md` § 12.

### 6.1 Barre de menus globale
*Conservé* : une barre sur chaque écran, menu de l'app active (pont DBusMenu et appmenu pour Qt, KDE et Chromium), éléments d'état, bande adaptée au fond d'écran, activités en cours.
*Change* : la barre est **transparente par défaut** (décision Q-19) : le texte et les glyphes suivent le ton du fond d'écran sous la barre. Quand une bande est nécessaire, c'est la Brume (classe barre) qui remplace le verre : réglage « Afficher l'arrière-plan de la barre des menus », fond d'écran sur lequel aucun des deux tons de texte ne tient 4,5:1, fenêtre plein écran, Réduire la transparence (bande opaque), Augmenter le contraste. **Une règle pour tous les écrans** (décision Q-45) : dès qu'un écran a besoin de la bande (fond d'écran trop chargé, fenêtre plein écran), la barre de chaque écran l'affiche ; seul le réglage choisi pour un écran précis reste propre à cet écran. Le nom du bureau s'affiche à droite ; les glyphes d'état sont redessinés sur la grille Grassfield (R-4.9.2) ; un mode compact suit les densités. Le plateau des icônes d'état d'apps tierces reste à construire.

### 6.2 Dock
Voir § 4.2. Réglages › Bureau et Dock regroupe :
- la forme du Dock (Ligne d'horizon, Étagère en Brume ou Plein air) ;
- sa position (en bas, à gauche, à droite) ;
- le masquage automatique ;
- les traits indicateurs de fenêtres.

### 6.3 Fenêtres
*Conservé* : fenêtres flottantes d'abord, avec tiling discret (ADR-0036) ; aperçu de tiling ; contrôles sur toutes les fenêtres via le plugin ; mode réduit sans plugin.
*Change* : la capsule (§ 4.1), l'état de la fenêtre active (R-4.1.8), le repli (§ 4.3), les ombres (`docs/design-system.md` § 7), les barres latérales bord à bord en Brume.

### 6.4 Vue d'ensemble et bureaux
*Conservé* : la Vue d'ensemble qui suit les gestes et **sa disposition** (décision Q-13) :
- une rangée de bureaux en haut ;
- les fenêtres du bureau courant dessous, avec le nom de leur app ;
- la bande des fenêtres réduites sous un trait (O7).

*Change* :
- **les bureaux deviennent nommables et persistants** (aujourd'hui « Bureau N »), renommables sur place ;
- le nom du bureau apparaît dans la barre de menus et dans le Dock (R-4.2.5) ;
- la différence avec Mission Control passe par les noms, la Brume, l'anneau d'accent et le mouvement propre (R-7.7) ;
- comme la disposition reste proche, la capture de la Vue d'ensemble est la plus surveillée au test D1b (§ 11).

### 6.5 Plateaux
*Change* : Stages devient **Plateaux / Plateaus** (R-4.8.2). Les groupes de fenêtres sont disposés en plateaux étagés en profondeur, chacun avec son nom, au lieu d'une bande de vignettes sur le côté.

### 6.6 Recherche et palette de commandes
*Conservé* : la Recherche (apps, réglages, calcul, fichiers, presse-papiers) et le périmètre fonctionnel de l'ADR-0067.
*Change* : l'ADR-0067 visait « Spotlight de macOS 27 en structure et en apparence ». Elle est reprise : la structure est libre, l'apparence est Grassfield (Brume, en-têtes en Inter, vocabulaire du § 4.8).

### 6.7 Réglages rapides et Le Fil
*Conservé* : un panneau unifié, l'historique des notifications.
*Change* :
- disposition des modules et animations propres ;
- l'historique s'appelle **Le Fil** ;
- Ne pas déranger et les modes de Concentration deviennent un seul mode, **Calme** (Q-42) ;
- la ligne de titre et les piles de notifications calquées sur macOS 27 sont redessinées.

### 6.8 Écran de verrouillage et connexion
*Conservé intégralement côté sécurité* : `WlSessionLock`, PAM, revue de sécurité obligatoire pour tout changement, même visuel (R12).
*Change* : Brume (classe verrouillage), horloge en Fraunces, fond issu de la collection Grassfield. « Changer d'utilisateur » n'apparaît que s'il y a plusieurs comptes (comportement de `docs/specs/security.md`).

### 6.9 Panneau Apps
*Change* : le champ de recherche est dans le panneau, pas dans une capsule séparée au-dessus (ADR-0024). Le titre « Apps » est en Fraunces.

### 6.10 Premier démarrage
L'assistant relève de l'ISO (ADR-0045). La maquette en sept étapes sert de référence à ce travail ; elle n'est pas requise pour la 1.0 du shell.

### 6.11 Quoi de neuf
Après une mise à jour, une fenêtre présente les notes signées de `grassfield-notes.json` (ADR-0033), sous la forme d'une alerte (design-system § 12.17) : le symbole, le titre en Inter gras, la version, trois nouveautés, « Continuer ». Si les notes sont absentes ou invalides, elle ne s'affiche pas.

### 6.12 Bureau et widgets
- Les icônes du bureau ont des libellés lisibles sur tout fond : sombres sur un fond clair, blancs sur un fond sombre, selon la luminance du fond.
- Les widgets sont en Brume (classe panneau), en trois tailles.
- Les widgets tiers ne sont pas dans la v1.

---

## 7. Comportements et interactions

- **R-7.1** Les animations sont fluides mais **jamais gratuites**. Chacune sert à comprendre ou à faire plaisir.
- **R-7.2** **Mouvement signature, la « pousse »** : la fenêtre croît depuis l'origine de l'action, monte, dépasse de 2 à 3 % et se pose (350 ms, ressort doux). Les courbes et durées sont en tokens ; les animations gardent leur vitesse quand leur cible change (ADR-0059).
- **R-7.3** Réduire les animations est respecté partout. Chaque animation a un équivalent en fondu de 100 ms au plus, défini dans la même pull request.
- **R-7.4** Les retours sonores sont discrets et optionnels, et utilisent la palette Grassfield (R-4.7.1).
- **R-7.5** Les gestes et raccourcis sont découvrables : chaque action de tiling est accessible par la capsule (R-4.1.4) et par le menu Fenêtre.
- **R-7.6** Les raccourcis gardent l'habitude macOS par la touche Super. Les symboles ⌘ s'affichent sur un clavier Mac et la forme texte sur un PC.
- **R-7.7** **Gestes** (détail dans `docs/design-system.md` § 8) :
  - aucun mouvement ne dépasse 650 ms ;
  - rien ne bouge sous le pointeur pendant un clic ;
  - le grain de la Brume ne bouge jamais ;
  - la Vue d'ensemble s'ouvre en 300 ms environ : la rangée des bureaux descend, les fenêtres glissent l'une après l'autre (décalage de 70 ms) et la bande des réduites monte ;
  - les menus sont instantanés : dessinés et utilisables dès la première image, ils poussent depuis leur titre (décision Q-54) ;
  - les panneaux et Le Fil entrent par leur bord en 650 ms, avec un léger dépassement.

---

## 8. Accessibilité et préférences

*Existant, conservé* :
- clair et sombre ;
- Réduire les animations, Augmenter le contraste, Réduire la transparence ;
- taille du texte de 1 à 1,3 ;
- transparence réglable ;
- noms accessibles sur les composants ;
- contraste A2 vérifié par les tests.

*À ajouter ou renforcer* :
- **R-8.1** Les densités Confort, Compacte et Dense (§ 5.4).
- **R-8.2** Un passage complet avec le lecteur d'écran Orca sur le shell et les apps, consigné dans `docs/testing/`.
- **R-8.3** Le focus est visible partout : anneau de 3 px en accent, hors de la forme, avec 2 px d'écart, au clavier seulement. Tout le shell se parcourt au clavier :
  - Ctrl+F2 pour la barre de menus ;
  - Ctrl+F3 pour le Dock (Tab pour avancer, Entrée pour ouvrir, Échap pour sortir) ;
  - les flèches dans la Vue d'ensemble.
- **R-8.4** Aucune information ne passe par la couleur seule : contrôles de fenêtre, indicateurs du Dock, états.
- **R-8.5** Chaque surface est vérifiée :
  - avec des textes français et anglais longs (+30 %) ;
  - en 1366 × 768 ;
  - en 2560 × 1600 à l'échelle 2.

  Les textes trop longs se coupent par une ellipse, avec le texte complet en infobulle.
- **R-8.6** Le mode sombre couvre toutes les surfaces : menus, alertes, feuilles, réglages rapides, notifications, apps. Il n'est jamais obtenu par des règles qui écrasent les styles.

---

## 9. Identité de marque

- Le nom, le symbole, les icônes, les fonds d'écran, les sons, les curseurs, les écrans de démarrage et de connexion forment un système cohérent et original (ADR-0040 et ADR-0042 conservés, avec les valeurs mises à jour).
- On doit sentir « c'est Grassfield » en moins de 5 secondes (test D1b).
- Aucun asset ni nom Apple.
- Le kit de marque passe à la palette v2 et à Fraunces pour ses titres ; Inter y reste pour le texte.
- La collection de fonds d'écran fait une place aux paysages des hauts plateaux (images commandées ou sous licence compatible, provenance dans `branding/LICENSES.md`).

---

## 10. Contraintes techniques et non-objectifs

**Contraintes**
- Construit pour Omarchy 4 : Hyprland 0.56.x ou 0.57.x (configuration en Lua), Quickshell 0.3.x, Qt 6.11.
- Session séparée : rien n'est modifié dans Omarchy, qui reste choisissable à la connexion. Seule exception : l'option « Accorder l'apparence », désactivée par défaut et expliquée dans Réglages, applique le thème et le fond de Grassfield à la session Omarchy quand la personne la choisit (Q-29).
- Plugin compositeur optionnel, avec un mode réduit annoncé.
- Performance : tests P1 (CPU au repos), P2 (mémoire), P3 (images à l'heure), P5 (session utilisable en 2 s ou moins). Inchangés.
- Code maintenable et documenté. Les ADR existantes sont respectées, **sauf les points remplacés par l'ADR-0068**. Les règles de travail sont dans `CLAUDE.md`.

**Non-objectifs**
- Copier macOS au pixel près, ou s'en rapprocher par mesure.
- Devenir un clone d'Elementary OS, de Deepin, de GNOME ou de Windows.
- Sacrifier la puissance de Linux au nom de la simplicité.
- Ajouter de la complexité visuelle inutile.
- **Pour la 1.0** :
  - le contrôle parental (décision Q-15 : après la 1.0) ;
  - les widgets tiers ;
  - l'assistant de premier démarrage dans le shell (il relève de l'ISO).

---

## 11. Critères de succès et tests

Une proposition est validée si :
1. elle renforce la sensation de qualité premium ;
2. elle est cohérente avec le design system (tokens, Brume, échelles) ;
3. elle est visiblement différente de macOS ;
4. elle reste familière dans les habitudes ;
5. elle tire parti de la stack technique ;
6. elle respecte les règles de ce document.

**Test D1 : différence avec macOS** (remplace F1 ; seuils validés le 30 novembre 2026 ; liste de référence élargie dans cette version) :

- **D1a, automatique.**
  - **Liste de référence** : les 62 couleurs de `test_no_token_copies_a_macos_system_colour`, plus les 48 couleurs système des HIG d'Apple (douze couleurs en clair, en sombre et dans les deux variantes à contraste augmenté).
  - **Toutes les couleurs** : chaque couleur de token est à CIE76 ΔE ≥ 9 de la liste. Les neutres, de saturation inférieure à 0,08, sont exemptés.
  - **Couleurs d'identité** (accents, Terre, couleurs de la capsule) : ΔE ≥ 20.
  - **Provenance** : aucun token nouveau ou modifié dont la source cite macOS (R-5.1.2).
  - **Mesure complémentaire** : les couleurs de la palette (§ 1) sont aussi à CIEDE2000 ≥ 9 des couleurs HIG et des gris système, sauf la Surface claire, fond presque neutre (5,7) ; méthode dans le rapport `preuves-d1a-d1b.md`.
  - **État au 1er décembre** : avec `design-tokens.json` fusionné sur `main` (`ffab149`), 181 couleurs sur 181 passent ; les couleurs d'identité sont entre 21,1 et 22,8.
- **D1b, test à l'aveugle.**
  - Au moins 8 personnes, dont au moins 4 utilisatrices de Mac.
  - Trois captures : bureau, fenêtre d'app, Vue d'ensemble.
  - Au moins 7 sur 8 répondent « ce n'est pas un Mac » en 3 secondes ou moins.
  - Au moins 6 sur 8 reconnaissent Grassfield en 5 secondes ou moins, après avoir vu le kit de marque.
  - Le protocole est prêt (rapport `preuves-d1a-d1b.md`, page « Preuves D1b » du canevas) ; le rapport est classé dans `docs/testing/runs/`.
- **D1c, revue juridique** avant toute sortie publique, sur la nouvelle direction.

**Point d'attention.** Avec un Dock centré en bas, des contrôles en haut à gauche, les arrondis de macOS 27, des icônes en carré arrondi et une Vue d'ensemble à la disposition conservée, la silhouette reste celle d'un Mac. Le test D1b repose donc sur les formes : la capsule, la ligne d'horizon du Dock, la Brume, les couleurs, Fraunces et les mots.
- Un **premier D1b est passé à la fin du lot 3**, sur les captures du bureau et d'une fenêtre d'app. S'il échoue, les formes sont reprises avant de continuer.
- D1b se juge sur la forme du Dock par défaut, la Ligne d'horizon. L'Étagère en Brume, plus proche du Mac, et le Plein air sont testés aussi, et leurs résultats sont transmis à la revue juridique (D1c).
- Si la Vue d'ensemble fait échouer D1b, sa disposition est rouverte (§ 13, Q-13).

**Tests conservés** : A2 (contraste), P1 à P5 (performance), sécurité (R12), C1 (stabilité sur longue durée), Q1 et Q3 (qualité du code).

---

## 12. Plan : tout avant la 1.0 publique

La 1.0 publique attend la fin du changement de direction et un test D1 réussi. Une pull request par lot, avec `just check`, `just test` et `just shot`.

| Lot | Contenu | Sortie |
|---|---|---|
| 0 | ADR-0068 acceptée ; ce cahier, `docs/design-system.md` et `CLAUDE.md` versés ; section « Design rules » de `CONTRIBUTING.md` remplacée ; modèle de pull request avec les règles R-x ; ADR-0067 reprise ; décisions ID-1 à ID-21 revues ; gel des travaux de parité ; `f1-reference-gaps.md` marqué historique | Documents et instructions des agents |
| 1 | Fondations :<br>• fusion de `design-tokens.json` ;<br>• test de provenance ;<br>• test D1a étendu à tous les tokens et à la liste HIG ;<br>• primitives d'espacement (24, 32) ;<br>• mécanisme de densité ;<br>• Fraunces intégrée et empaquetée (R-5.3.3) ;<br>• prototype de Brume avec grain sur une surface, mesuré (P3 sur trois profils, A2) ;<br>• tests épinglés mis à jour | Tokens, `Appearance.qml`, `Material.qml`, shader du grain, empaquetage de la police |
| 2 | Capsule (apps et plugin), menu de disposition, ligne d'horizon de la fenêtre active, repli sans Genie | `WindowControls.qml`, `Titlebar.cpp`, `GenieDraw.cpp`, `Minimize.cpp` |
| 3 | Dock :<br>• formes Ligne d'horizon et Étagère en Brume, réglage en direct ;<br>• traits indicateurs ;<br>• attention sans saut ;<br>• pas de grossissement, de rebond, de poof ni d'éventail ;<br>• dossiers en panneau.<br>Premier D1b à la fin du lot | `shell/dock/`, `docs/specs/dock.md`, `apps/settings/`, rapport D1b |
| 4 | Brume sur toutes les surfaces, ombres, menus, barres latérales et barres d'outils, couleurs végétales, alias fontconfig retirés, symboles sur la grille Grassfield (`icon_strokes.py` recalculé), retrait de `glass.*` | `looknfeel.lua`, `windows.lua`, composants `Grassfield.Ui`, `fonts.conf`, `branding/icons/` |
| 5 | Bureaux nommables et Vue d'ensemble ; Plateaux ; Recherche et panneau Apps | `shell/overview/`, `shell/stages/`, `shell/search/`, `shell/apps/` |
| 6 | Pousse et repli selon la spec de mouvement, sons, Réglages rapides, Le Fil, lexique dans les fichiers de traduction, Quoi de neuf, écran de verrouillage (revue de sécurité) | `shell/overlay/`, `shell/notifications/`, `shell/security/lock/`, `translations/` |
| 7 | D1a, D1b et D1c ; revue juridique ; rc10, puis 1.0 | `docs/testing/`, notes de version |

---

## 13. Décisions du propriétaire

| N° | Date | Question | Décision |
|---|---|---|---|
| Q-1 | 30 nov. | Silhouette du Dock | Flottant et centré en bas, avec une forme originale (R-4.2.6). |
| Q-2 | 30 nov. | Police de titres | **Fraunces** (R-5.3.2). |
| Q-3 | 30 nov. | Côté des contrôles | **À gauche par défaut**, la droite en réglage (R-4.1.5). |
| Q-4 | 30 nov. | Nom de Stages | **Plateaux / Plateaus** (R-4.8.2). |
| Q-5 | 30 nov. | Seuils de D1 | **Validés** (§ 11). |
| Q-6 | 30 nov. | Forme du Dock | **Ligne d'horizon** (par défaut) **ou Étagère en Brume**, au choix (R-4.2.6). |
| Q-7 | 30 nov. | Forme des contrôles | **Capsule** (R-4.1.3). |
| Q-8 | 1er déc. | Matériau | **Au choix** : Opaque, Brume (par défaut), Brume légère (§ 5.2). |
| Q-9 | 1er déc. | Typographie | **Validée** : Inter pour le texte, Fraunces pour les titres (§ 5.3). |
| Q-10 | 1er déc. | Couleurs | **Validées**, avec Terre `#9B4A35` pour fermer au survol (R-4.1.3). |
| Q-11 | 1er déc. | Arrondis | **Ceux de macOS 27** (R-4.5.1). |
| Q-12 | 1er déc. | Forme des icônes d'app | **Carré arrondi conservé**, dessin Grassfield (R-4.9.1). Le galet et la terrasse ne sont pas retenus. |
| Q-13 | 1er déc. | Vue d'ensemble | **Disposition actuelle conservée** (§ 6.4). Les « Terrasses » ne sont pas retenues. Rouverte seulement si D1b échoue. |
| Q-14 | 1er déc. | Lexique | **Adopté**, sur la proposition (R-4.8.5). |
| Q-15 | 1er déc. | Contrôle parental | **Après la 1.0** (§ 10). |
| Q-16 | 1er déc. | Couleurs finales | **Palette v2** (§ 1, R-5.5.1), qui remplace `#195E3F` et `#26763F`. |
| Q-17 | 1er déc. | Fenêtre active | **Ligne d'horizon adoptée** (R-4.1.8). |
| Q-18 | 1er déc. | Langue des fichiers de règles et de design | **Anglais** (R-0.6). |
| Q-19 | 9 déc. | Matière de la barre de menus | **Transparente par défaut** (§ 6.1) ; la Brume de la classe barre quand une bande est nécessaire. |
| Q-20 | 10 déc. | Icônes des apps tierces | **MacTahoe gardé** comme couche par défaut ; le risque est porté à la revue juridique D1c. |
| Q-21 | 10 déc. | Dock sur plusieurs écrans | **Un Dock par écran** par défaut ; un seul Dock qui suit l'écran actif reste un réglage (R-4.2.7). |
| Q-22 | 10 déc. | Écran actif | **L'écran de la fenêtre active**, sinon celui du pointeur ; règle de l'OSD, des bannières, du Fil et de la Recherche (R-4.2.7). |
| Q-23 | 10 déc. | Entrée des panneaux | **Dépassement d'environ 1,7 %** (courbe `0.3, 0.9, 0.3, 1.08`) ; un fondu sous Réduire les animations (R-7.7). |
| Q-24 | 10 déc. | Périmètre de la 1.0 | **Tout est gardé** : fenêtres annexes d'Activité, effet Rétrécissement, vue Automatique, Store sans catalogue. |
| Q-25 | 10 déc. | Noms | L'app de capture s'appelle **Capture** (FR et EN) ; l'outil « Focus » de l'éditeur devient **Halo** ; le sélecteur d'émojis s'ouvre par **« Émojis et caractères… »** (EN « Emoji & Characters… »). |
| Q-26 | 10 déc. | Apps libadwaita | **Une feuille générée depuis les jetons** (`~/.config/gtk-4.0/gtk.css`), sans `GTK_THEME`. |
| Q-27 | 10 déc. | Alerte visuelle | **Un réglage d'Accessibilité, désactivé par défaut** : le bord de l'écran s'éclaire en Brume lors d'une alerte sonore ; un fondu sous Réduire les animations. |
| Q-28 | 10 déc. | Silence et sons | **Silence et Calme coupent aussi les sons d'alerte des apps** ; les retours d'une action de la personne (capture, corbeille, volume) restent. |
| Q-29 | 10 déc. | « Accorder l'apparence » | **Gardée**, au choix de la personne ; seule exception au « rien n'est modifié dans Omarchy » (§ 10). |
| Q-30 | 10 déc. | Écran de connexion | **SDDM abandonné** : toutes les installations passent par greetd ; l'installeur bascule les anciennes (revue R12). |
| Q-31 | 10 déc. | Plusieurs comptes | **Choix de compte** sur l'écran de connexion quand il y en a plusieurs, au clavier (revue R12). |
| Q-32 | 10 déc. | Imprimer | **Fichier › Imprimer… et Super+P** dans la Visionneuse et Mémos, sur la feuille d'impression recomposée. |
| Q-33 | 10 déc. | Papier des mémos | **Six papiers tirés de la palette** (Or, Lichen, Sauge, Lac, Terre, Surface claire), dans un ordre propre ; les mémos existants migrent. |
| Q-34 | 10 déc. | Droite à gauche | **Après la 1.0** ; une ADR et une pseudo-langue avant toute langue de ce type. |
| Q-35 | 10 déc. | Formes à recomposer | **Directions de l'audit** (`docs/testing/ui-audit-2026-12-09.md`), captures à chaque changement. |
| Q-36 | 10 déc. | Panneau Apps au clavier | **F4**. |
| Q-37 | 10 déc. | Effacer l'historique du presse-papiers | **Toujours confirmé**, comme dans Réglages. |
| Q-38 | 10 déc. | Son des notifications | **Un son discret de la famille Grassfield**, coupé par Silence et Calme, avec son interrupteur dans Réglages › Son. |
| Q-39 | 10 déc. | Configuration Hyprland personnelle | **Un avis au premier lancement** et un fichier `~/.config/grassfield/hypr/user.lua` inclus pour les ajouts personnels. |
| Q-40 | 10 déc. | Mises à jour et installations d'outils | **Une interface Grassfield** pilote les étapes (progression, erreurs) à la place du terminal d'Omarchy (revue R12). |
| Q-41 | 10 déc. | Fenêtres annexes d'Activité | **Regroupées** en vues de la fenêtre principale (Processus, Performances, Historique des apps) ; tout leur contenu est gardé (Q-24 : rien ne sort de la 1.0, la forme change). |
| Q-42 | 10 déc. | Calme et Silence | **Fusionnés** : un seul mode, « Calme », avec ses horaires et ses exceptions ; « Silence » disparaît comme nom séparé ; Q-28 et Q-38 s'appliquent à ce mode. |
| Q-43 | 12 déc. | Chromium et la barre de titre du système | **Cadre propre dans la session Grassfield** : au lancement, Chromium fermé, le lanceur de la session décoche « Utiliser la barre de titre et les bordures du système » dans le profil ouvert et dans les autres profils (OD-4), pour que la capsule soit dans la barre d'onglets ; le réglage étant celui du profil, Chromium dessine aussi son cadre dans la session Omarchy (sans boutons, Omarchy les vide). **Amendement, décision du propriétaire du 14 décembre 2026 (OD-4)** : Grassfield impose son apparence (cadre propre, apparence GTK) dans tous les profils Chromium, y compris un profil avec un thème de couleur personnel ; ce thème est remplacé, le clair ou le sombre est conservé, et une copie des préférences reste à côté (`Preferences.grassfield-backup`). |
| Q-44 | 12 déc. | Ligne de la fenêtre active | **Retirée** : aucune fenêtre ne porte plus de ligne de 2 px en haut, ni dans les apps ni dans les barres de titre du plugin (demande du propriétaire sur la session réelle). La fenêtre active se reconnaît à son ombre, sa sélection en accent, sa capsule pleine et son titre (R-4.1.8). La ligne d'horizon reste la forme du Dock ; D1b se juge sans la ligne de fenêtre. |
| Q-45 | 12 déc. | Transparence de la barre de menus sur plusieurs écrans | **Une règle pour tous les écrans** : la bande que la barre affiche d'elle-même (fond d'écran sur lequel aucun ton de texte ne tient 4,5:1, fenêtre plein écran) s'affiche sur la barre de chaque écran dès qu'un écran en a besoin ; la barre n'est plus transparente sur un écran et en bande sur l'autre. Le réglage « Afficher l'arrière-plan » choisi pour un écran précis reste propre à cet écran (§ 6.1). |
| Q-46 | 12 déc. | Survol des contrôles (audit du 12 déc., D1) | **Immédiat, fondu en sortie** : le fond de survol est visible dans l'image où le pointeur arrive, et s'efface en `motion.fast` quand il part ; un appui se voit aussitôt. Une seule règle pour tous les contrôles, le Dock et la capsule (`docs/design-system.md` § 8 et § 16.1). |
| Q-47 | 12 déc. | Flou pendant un fondu (audit du 12 déc., C3) | **Seuil de teinte** : le flou d'une surface en Brume qui fond s'allume quand sa teinte passe un seuil à l'entrée et s'éteint quand elle repasse sous ce seuil à la sortie ; le saut a lieu en milieu de fondu, jamais à la première ni à la dernière image. |
| Q-48 | 12 déc. | Fond des fenêtres tierces (audit du 12 déc., C4) | **Aligné sur les apps Grassfield** : une fenêtre GTK, libadwaita, Qt ou KDE prend `windowBackground` comme fond ; ses cartes et listes encadrées prennent `groupFill`, comme les groupes de Réglages. |
| Q-49 | 12 déc. | Tailles de symboles (audit du 12 déc., T1) | **Les tailles optiques 16, 20 et 24 seulement** : les symboles dessinés à 14 passent à 16, ceux à 18 et 22 passent à 20 ; les boîtes des boutons ne changent pas. |
| Q-50 | 12 déc. | Corps du Store (audit du 12 déc., T6) | **13 px, comme les autres apps** : le Store suit l'échelle typographique commune et Taille du texte ; pas d'exception. |
| Q-51 | 12 déc. | Capsule « En cours » (ADR-0074) | **Construite comme l'ADR la recommande** : elle s'avance d'elle-même aux moments seulement (fin, échec ou arrêt, fin d'une minuterie, appel entrant) ; pendant Calme, aucun moment sauf un appel d'une app que Calme laisse passer ; une ligne (icône, titre, temps ou pourcentage, ligne d'horizon) ; le survol de l'élément l'ouvre après le délai des infobulles ; le nom « En cours » / « In Progress » est gardé ; l'arrondi est celui des menus (`radius.menu`), jamais une pilule. |
| Q-52 | 12 déc. | La Brume selon le moment du jour | **Oui** : la teinte de la Brume et la couleur des ombres suivent les phases du fond d'écran (aube, jour, soir, nuit), chaque teinte de phase étant un jeton qui passe D1a et A2 sur les trois niveaux ; le passage suit celui du fond (`wallpaper.phaseFadeMs`) ; Contraste accru, Réduire la transparence, la Brume opaque et un fond sans phases reprennent la teinte du jour. |
| Q-53 | 12 déc. | La ligne d'horizon, fil conducteur | **Oui** : la ligne de 2 px du Dock devient la forme de tout progrès et de toute attente (copies, téléchargements, pistes des curseurs, chargement, pages d'Apps, attente d'un dépôt à ressort) ; jamais en haut d'une fenêtre (Q-44), jamais seule porteuse du sens (un nombre, une longueur ou un mot l'accompagne). |
| Q-54 | 12 déc. | Sprout pour tout ce qui naît d'un endroit | **Oui** : une fenêtre depuis sa tuile du Dock, un menu depuis son titre, un dossier depuis son icône, la capsule depuis son élément poussent depuis leur source (`motion.sprout*`) ; sans source visible, un fondu ; sous Réduire les animations, un fondu de 100 ms au plus. |
| Q-55 | 12 déc. | Illustrations des états vides | **Oui** : les états vides et les premiers lancements prennent une petite scène des Highlands (famille `GrassfieldArtwork`) dans `StateMessage` ; décorative, le titre et la phrase portent le sens ; chaque dessin passe la revue juridique D1c. |
| Q-56 | 12 déc. | Délai des infobulles | **500 ms partout** : un seul délai (`control.tooltipDelay`) ; le Dock s'aligne (il était à 250 ms) ; l'infobulle suivante dans la fenêtre de chaleur reste immédiate. |
| Q-57 | 12 déc. | Fluidité des gestes phares | **99 % d'images à l'heure** sur la Vue d'ensemble, le changement de bureau, Sprout et le redimensionnement des fenêtres ; la porte P3 générale reste à 95 % (`docs/testing/gates.md`). |
| Q-58 | 12 déc. | Troisième forme du Dock | **Plein air** (nom confirmé par le propriétaire), « complètement transparent » (demande du propriétaire) : ni étagère ni ligne d'horizon, les icônes seules sur le fond d'écran avec leurs traits (R-4.2.4), le séparateur et le voile de Brume au survol (R-4.2.1, R-4.2.6). La Ligne d'horizon reste la forme par défaut. Valeur `dock.form` : `open`. |
| Q-59 | 13 déc. | Comptes dans Réglages | **Un panneau Utilisateurs complet**, via AccountsService (ADR-0077) : la liste des comptes ; ajouter un compte, standard ou administrateur ; supprimer un compte en gardant ou en effaçant son dossier personnel ; changer le nom complet, la photo et le mot de passe ; donner ou retirer le droit d'administrateur (le groupe `wheel`). Les changements d'un autre compte et du droit d'administrateur demandent le mot de passe d'un administrateur (polkit) ; son propre nom complet et sa propre photo ne demandent rien, comme AccountsService le prévoit ; son propre mot de passe passe par PAM comme `passwd`, avec le mot de passe actuel et sans administrateur, et le Coffre suit (décisions du 13 déc.). Le dernier administrateur ne perd jamais ce droit et le compte en cours n'est jamais supprimé ; l'écran verrouillé montre la photo d'AccountsService d'abord, puis `~/.face` (revue R12). |
| Q-61 | 24 déc. | Ctrl+←/→ et Ctrl+1 à 9 | **Rendus aux apps** : les bureaux passent sur Super+Alt+←/→ et Super+Ctrl+1 à 9, avec Maj la fenêtre suit ; un réglage du Clavier rend Ctrl aux bureaux (ADR-0098, qui modifie l'ADR-0002). |
| Q-62 | 24 déc. | Réduire la transparence | **100 % opaque** : plus aucun texte ne passe à travers un panneau. |
| Q-63 | 24 déc. | Ouverture d'un fichier texte | **Un éditeur graphique par défaut** ; Neovim reste dans « Ouvrir avec », et le choix de la personne gagne toujours. |
| Q-64 | 24 déc. | Portable sur batterie | **Veille après 15 minutes d'inactivité** ; jamais sur secteur. |
| Q-65 | 24 déc. | Sanaga et Notes dans le Dock | **Épinglés seulement une fois au style de Grassfield** ; d'ici là, installés mais pas dans le Dock par défaut. Fait le 25 décembre dans leurs dépôts (capsule, police, icônes, menus dans la barre) : ils restent épinglés, et la rc15 ne se publie qu'avec ces versions. |
| Q-83 | 24 déc. | Super, touche de commande des apps (audit du 24 déc.) | **Oui, pour toutes les lettres** : Super+S enregistre, Super+T ouvre un onglet, Super+F cherche ; Q, W, M et H restent à la fenêtre ; Super+Ctrl est au shell (Le Fil : Super+Ctrl+H ; flottante ou en mosaïque : Super+Ctrl+G) ; Super+/ montre les raccourcis (ADR-0098). Numérotée Q-60 jusqu'au 26 décembre. |
| Q-84 | 26 déc. | Les touches suivent leur signe | Super+-, Super+, ou Super+/ : **la touche qui écrit ce signe** sur le clavier choisi, et non sa place sur un clavier américain ; un chiffre est la touche du chiffre, avec ou sans Maj. Une touche tenue se répète après 500 ms. F1 est l'aide de l'app ; la liste des raccourcis est sur Super+/ et Super+F1 (et F1 sur le bureau). *Appliquée, à confirmer ; pour revenir : `config/hypr/grassfield/keys.lua`.* |
| Q-85 | 26 déc. | La touche Super seule | Pressée et relâchée seule, elle **ouvre Apps**. Les autres habitudes de Windows (Super+L, Super+D, Super+E…) sont derrière un second interrupteur, éteint : elles prendraient les commandes des apps (Super+V colle). *Appliquée, à confirmer ; pour revenir : deux interrupteurs dans Réglages › Clavier.* |
| Q-86 | 26 déc. | Des raccourcis à soi | **Changés dans Réglages** en cochant Super, Ctrl, Alt, Maj et en tapant la dernière touche ; copier, coller et les autres commandes des apps ne changent pas. Une touche déjà prise est dite avant ; l'autre action n'a alors plus de raccourci. Les touches rémanentes existent (ADR-0097). *Appliquée, à confirmer ; pour revenir : « Tout remettre », ou effacer `~/.config/grassfield/shortcuts.lua`.* |
| Q-87 | 26 déc. | Le bouton d'alimentation | **Il ouvre une petite fenêtre**, Mettre en veille en premier, sans compte à rebours ; écran verrouillé, il met en veille. Un appui n'éteint jamais seul. *Appliquée, à confirmer ; pour revenir : `shell/shell.qml`, `power button`.* |
| Q-88 | 26 déc. | Redémarrer, Éteindre, Fermer la session | **L'action est le bouton par défaut** (Entrée), parce que la question agit d'elle-même à la fin de son compte à rebours ; Échap annule. C'est la seule exception à « un bouton qui détruit n'est jamais celui par défaut ». Une session dont la dernière fenêtre se ferme finit alors de se fermer seule. *Appliquée, à confirmer ; pour revenir : `cancelFirst` dans `ConfirmDialog.qml`.* |
| Q-89 | 26 déc. | La musique et la veille | Un son ou un film qui joue **retient la veille automatique seulement** : l'écran s'éteint et la session se verrouille à leur heure, sauf si le lecteur demande davantage. *Appliquée, à confirmer ; pour revenir : `IdleModel.autoSleepArmed`.* |
| Q-90 | 26 déc. | Changer d'utilisateur | **Un bouton sur l'écran verrouillé** (§ 6.8) ouvre un écran de connexion à côté ; la session verrouillée reste ouverte. Au plus quatre personnes à la fois ; qui revient tape son mot de passe deux fois (ADR-0096, revue R12). *Appliquée, à confirmer ; pour revenir : le bouton, l'unité et la règle de l'ADR-0096.* |
| Q-91 | 26 déc. | Cliquer sur une notification | **L'action de l'app, sinon sa fenêtre, sinon l'app qui s'ouvre.** Une notification qui ne mène nulle part reste dans Le Fil au lieu de disparaître. *Appliquée, à confirmer ; pour revenir : `CenterLogic.clickPlan`.* |
| Q-92 | 26 déc. | Minuteurs et rappels | **Avec des mots**, dans la Recherche ou dans Le Fil (« minuteur 10 min », « rappel 15 h appeler Awa »). Il sonne même pendant Calme, une demi-minute, avec « Arrêter » ; la sourdine de l'ordinateur reste respectée. Il ne réveille pas un ordinateur en veille : il sonne au réveil et dit son heure. *Appliquée, à confirmer ; pour revenir : `CountdownsLogic`, jetons `notification.ring*`.* |
| Q-93 | 26 déc. | Le son | Au-dessus de 100 % : **un réglage, éteint**, jusqu'à 150 %, avec un repère à 100 %. Baisser le volume d'une sortie muette la laisse muette. Un curseur par app, quand elle joue, dans le menu Son, les Réglages rapides et Réglages › Son. *Appliquée, à confirmer ; pour revenir : `sound.above100` ; `AppVolumes.qml`.* |
| Q-94 | 26 déc. | La barre des menus trop pleine | Le jour de la semaine s'efface d'abord, puis les éléments d'état vont derrière **un « … » qui les montre**, la date en dernier. Rien ne disparaît sans qu'on puisse le trouver. Les symboles suivent Taille du texte. *Appliquée, à confirmer ; pour revenir : `ClockFormat.dateFits`, `StatusMoreMenu.qml`.* |
| Q-95 | 26 déc. | Micro et caméra en cours d'usage | **Un signe dans la barre, avec le nom de l'app, toujours montré** : aucun réglage ne le cache. *Appliquée, à confirmer ; pour revenir : `InputUse.qml`.* |
| Q-96 | 26 déc. | Le Dock : écran, place, noms | Un Dock unique suit **la fenêtre active** (Q-22) et attend la fin d'un geste. Trop long, il laisse de côté les apps récentes, puis les apps gardées qui ne tournent pas ; Fichiers, Apps, les dossiers et la corbeille restent. Une app fermée dit à quoi elle sert (« Sanaga · Navigateur web »). *Appliquée, à confirmer ; pour revenir : `Geometry.followScreen`, `Geometry.leftOut`, `Indicators.trade`.* |
| Q-97 | 26 déc. | Un nom déjà pris | Dans Fichiers, « Remplacer » **met l'ancien à la corbeille**. Sur le bureau et dans un dossier du Dock, sans question : les deux sont gardés, avec un numéro. Un document d'un serveur que quelqu'un d'autre a changé : les deux versions sont gardées, et une notification le dit (ADR-0093, ADR-0100). *Appliquée, à confirmer ; pour revenir : `GrassfieldAskUserAction::answerConflict`, `copy-into.py`.* |
| Q-98 | 26 déc. | Le bureau | Les clés USB s'y montrent (allumé) ; un widget sans place revient quand la place revient ; un lanceur inconnu dit sa commande et demande avant de démarrer ; les fichiers en trop sont derrière une tuile qui ouvre Fichiers ; regrouper par type est un choix, éteint. *Appliquée, à confirmer ; pour revenir : Réglages › Bureau et Dock ; `Placements.layout`.* |
| Q-99 | 26 déc. | L'aide | **Une feuille de douze pages courtes** dans le menu Grassfield, trouvée aussi par la Recherche. Ni page web ni app : elle marche sans réseau et le premier soir. *Appliquée, à confirmer ; pour revenir : la ligne « Aide » de `SystemMenu.qml`.* |
| Q-100 | 26 déc. | Revenir à Omarchy | **Une ligne dans Réglages › Général** et une entrée dans le lanceur d'Omarchy pour le retour. Rien sur l'écran de connexion (ADR-0071). *Appliquée, à confirmer ; pour revenir : `GeneralPage.qml`.* |
| Q-101 | 26 déc. | Fenêtres nouvelles, fenêtres qui demandent l'attention | Une fenêtre qui couvrirait exactement une autre s'ouvre **32 px plus bas et plus à droite**. Une app qui veut passer devant **attend** si la personne est en train de taper ; le Dock porte la marque. Une fenêtre en mosaïque garde sa barre de titre ; la tirer l'en sort. *Appliquée, à confirmer ; pour revenir : `placement.lua` (`cascade`), `core.lua` (`attention`).* |
| Q-102 | 26 déc. | Écrans débranchés, bureaux vides | Les fenêtres d'un écran débranché viennent sur celui qui reste et **repartent avec lui**, sauf si la personne les a déplacées. Super+Alt+→ ne crée qu'un bureau vide à la fin. *Appliquée, à confirmer ; pour revenir : `config/hypr/grassfield/`.* |
| Q-103 | 26 déc. | Les apps qui dessinent leur propre barre | La disposition des fenêtres se choisit **dans le menu du Dock** (« Disposition de la fenêtre… ») et dans la Vue d'ensemble ; leur barre reste la leur. Le clic droit sur une barre de Grassfield ouvre le menu de la fenêtre. *Appliquée, à confirmer ; pour revenir : `DockMenu.qml`, `Titlebar.cpp`.* |
| Q-104 | 26 déc. | Un ordinateur sans carte graphique | **Opaque, sans flou, animations réduites**, réglés une fois à la place des valeurs d'origine, et dits dans Réglages › Apparence ; remis quand une carte graphique dessine de nouveau. *Appliquée, à confirmer ; pour revenir : Réglages › Apparence.* |
| Q-105 | 26 déc. | Effets et densités | Les trois profils du § 5.2 règlent le flou (3 passes, 2, aucune) sous le nom « Effets », **Équilibré** d'origine. La densité agit aussi sur les listes, les barres latérales, la Recherche et les Réglages rapides ; la barre des menus et les barres de titre gardent leur hauteur. *Appliquée, à confirmer ; pour revenir : Réglages › Apparence ; `Appearance.blurPasses`.* |
| Q-106 | 26 déc. | Icônes et kit de marque | **Fichiers, Réglages et la Visionneuse ont un dessin à eux** (R-4.9.1), au lieu de ceux de MacTahoe. Sur le kit de marque, le nom « Grassfield » est écrit en Fraunces, dans la palette v2. À regarder par le propriétaire, puis par la revue D1c. *Appliquée, à confirmer ; pour revenir : `icons-aliases.txt` ; `branding/brandkit-proposal/`.* |
| Q-107 | 26 déc. | Le Store | Plusieurs apps en attente : **un seul mot de passe**, chacune nommée. Fermer la fenêtre ne les arrête plus ; elles sont dans « En cours ». « Arrêter » pendant le téléchargement seulement. Une app vient avec sa traduction ; désinstaller demande toujours, seule. *Appliquée, à confirmer ; pour revenir : `Operations::startNext`, `StoreBackend::quitWhenIdle` (ADR-0037).* |
| Q-108 | 26 déc. | Mises à jour et installation | Quand le serveur de Grassfield ne répond pas, **« Mettre à jour sans Grassfield »** est proposé. Le script d'installation pose une question et demande un mot de passe, au début. « Quoi de neuf » montre trois lignes, puis toutes. Instantanés du système et firmware sont dans Mises à jour. *Appliquée, à confirmer ; pour revenir : `grassfield-update-run`, `grassfield-install.sh.in`.* |
| Q-109 | 26 déc. | Une recherche sans réponse | **« Rechercher dans le Store » et « Rechercher sur Internet »**, avec le navigateur et le moteur de la personne ; rien ne part avant qu'elle ne choisisse. Un nom n'est pas un ordre : « ordinateur » ne met pas en veille (ADR-0099). *Appliquée, à confirmer ; pour revenir : `Search.elsewhere`.* |
| Q-110 | 26 déc. | L'ordre d'Apps | **Ce que la personne place vient d'abord**, le reste suit par nom ; un dossier se fait en posant une app sur une autre. Le clic droit ouvre un menu. Pas de ligne « souvent utilisées » : elle bougerait toute seule. *Appliquée, à confirmer ; pour revenir : Présentation › Ranger par nom.* |
| Q-111 | 26 déc. | Émojis et caractères | Lettres accentuées, signes, monnaies et flèches s'ajoutent aux émojis ; **une seule couleur de peau** pour tous ; mots français ; Super+; l'ouvre aussi. Ce qui était copié revient après l'émoji (ADR-0034). *Appliquée, à confirmer ; pour revenir : `Characters.js`, `Emoji.lend`.* |
| Q-112 | 26 déc. | Fermer un mémo | **Fermer range le mémo, il est gardé** ; « Supprimer le mémo… » est une autre commande, et demande (ADR-0051). *Appliquée, à confirmer ; pour revenir : « Afficher tous les mémos ».* |
| Q-113 | 26 déc. | Capture et Visionneuse | L'image d'une fenêtre a sa barre et ses coins arrondis, sans ce qui la couvre. « Pivoter » dans la Visionneuse **tourne le fichier**, là où rien n'est perdu ; recadrer et réduire font toujours un nouveau fichier. « Autre dossier… » pour les captures. *Appliquée, à confirmer ; pour revenir : `capture.location` ; `ImageView.qml`.* |
| Q-114 | 26 déc. | Partager son écran dans un navigateur | **Un seul choix pour un partage**, au lieu de deux questions dont la seconde laissait l'image blanche. « Se souvenir » reste décoché, et une phrase dit que ce choix vaut tant que l'app est ouverte. Le propriétaire avait refusé un autre remède le 8 novembre : **à confirmer en premier**. *Appliquée, à confirmer ; pour revenir : `grassfield-portal`, ADR-0035.* |
| Q-115 | 26 déc. | Accessibilité | Le lecteur d'écran est **Orca**, installé depuis Réglages quand on le demande ; Super+F5. Filtres de couleur (Super+Alt+9), clavier à l'écran, zoom qui suit ce qu'on tape. Ce qui n'existe pas encore est dit. *Appliquée, à confirmer ; pour revenir : Réglages › Accessibilité (ADR-0095).* |
| Q-116 | 26 déc. | Réseau et Bluetooth | Un VPN ajouté par un fichier **arrive éteint**. Un changement d'adresse est un essai : sans réseau, l'ancien revient seul. Le pare-feu s'allume dans le terminal d'Omarchy, après une feuille qui l'explique. L'ordinateur est visible en Bluetooth tant que la page est ouverte. *Appliquée, à confirmer ; pour revenir : Réglages › Réseau, Bluetooth.* |
| Q-117 | 26 déc. | Des outils du quotidien, à leur place | **Pas de page « Outils »** : partage de connexion, polices, profil de couleur, rotation de l'écran, sauvegarde (Déjà Dup), numérisation, chacun dans la page où on le cherche. Rouvrir les apps à l'ouverture de session et tourner l'écran sont éteints d'origine (ADR-0095). *Appliquée, à confirmer ; pour revenir : l'interrupteur de chacun.* |
| Q-118 | 26 déc. | Langues, régions, comptes | Dates et nombres suivent **la région choisie, dans toutes les apps** ; les noms suivent la langue des mots. Une langue que Grassfield ne parle pas : la liste le dit avant, et les dates suivent l'anglais. Un nouveau compte choisit sa langue ; l'écran de connexion la suit. Japonais, chinois et coréen passent par Omarchy. *Appliquée, à confirmer ; pour revenir : Réglages › Général › Langue et région ; Utilisateurs.* |
| Q-119 | 26 déc. | Fichiers | Les dossiers de la personne portent leur nom dans sa langue, **sans être renommés sur le disque**. Chercher dans le contenu des documents est **proposé, pas installé d'office** (ADR-0027). Renommer plusieurs éléments s'ouvre sur « Nom et numéro ». Une archive reçue d'une autre app s'ouvre dans Fichiers. *Appliquée, à confirmer ; pour revenir : `shownFolderName`, `documentindex.*`.* |
| Q-120 | 26 déc. | Réglages d'origine | « Rétablir » **ne touche pas** aux apps du Dock, à l'historique du presse-papiers, au lecteur d'écran, ni à ce qui appartient à l'ordinateur (réseau, écrans, clavier, comptes). Un fichier de réglages abîmé est gardé, et le dernier bon est proposé. *Appliquée, à confirmer ; pour revenir : `Restore.js`, `SettingsStore.keepLast`.* |
| Q-121 | 26 déc. | Les mots | « Mettre en veille » (jamais « suspendre »), « Étiquettes » (jamais « tags »), « app », « Arrêter », « autorisation », « construire » : la table est dans `docs/design-system.md` § 13, et un contrôle refuse les mots retirés. *Appliquée, à confirmer ; pour revenir : `tests/ci/ui_names.py`, les traductions.* |
| Q-122 | 26 déc. | Les ADR livrées sans être acceptées | Quatorze décisions livrées se disaient « proposées » : elles sont **acceptées telles que construites**, par délégation. L'ADR-0023 (une seule définition de construction) n'a jamais été faite et le dit. *Appliquée, à confirmer ; pour revenir : `docs/decisions/`.* |
| Q-123 | 26 déc. | Un document ouvert depuis un serveur | **Fichiers en garde une copie de travail** et renvoie chaque enregistrement. Si le serveur ne répond pas, rien n'est perdu : la copie reste, une notification le dit, et l'envoi reprend (ADR-0093). *Appliquée, à confirmer ; pour revenir : l'unité `grassfield-server-documents.service`.* |
| Q-124 | 26 déc. | La corbeille, les archives, Annuler | La corbeille dit quand et d'où chaque élément a été jeté. Un double-clic ouvre une archive, sauf une bande dessinée (`.cbz`) ou une image disque. Annuler « Dupliquer », « Compresser » ou « Décompresser » **met le résultat à la corbeille**, sans l'effacer. *Appliquée, à confirmer ; pour revenir : `docs/specs/files.md`.* |
| Q-125 | 26 déc. | Horloge mondiale, activité de l'ordinateur | L'horloge mondiale d'un contributeur est reprise, **éteinte d'origine** ; elle dit à quel service elle demande la météo. Le widget Système montre aussi le réseau ; pas d'élément de plus dans la barre. *Appliquée, à confirmer ; pour revenir : `menubar.showWorldClock`.* |
| Q-126 | 26 déc. | Pavé tactile, hibernation | Éteint par sa touche, le pavé **revient seul** quand la dernière souris s'en va. « Hiberner » n'est proposé que s'il est configuré, et agit aussitôt, comme « Mettre en veille ». *Appliquée, à confirmer ; pour revenir : `Touchpad.qml`, `Power.canHibernate`.* |
| Q-127 | 26 déc. | Le partage de connexion et le pare-feu | L'accès ouvert dans le pare-feu **reste ouvert** quand on arrête le partage ; une ligne le dit et permet de le fermer. Le mot de passe du réseau partagé se lit en clair sur sa feuille : on le lit à un invité. *Appliquée, à confirmer ; pour revenir : Réglages › Wi-Fi ; `HotspotGroup.qml`.* |

Toutes les questions de direction sont tranchées.

Q-84 à Q-127 ont été prises par délégation pendant les corrections du second audit (`docs/testing/ui-audit-2026-12-25.md`). Le propriétaire les confirme ou en revient une par une ; la liste courte, la plus importante d'abord, est dans `docs/testing/decisions-2026-12-26.md`. Les numéros Q-66 à Q-82 sont ceux d'autres demandes ouvertes.

---

## Annexe A : ancienne règle → nouvelle règle

| Avant (parité macOS) | Maintenant |
|---|---|
| « Le plus proche de macOS 27 » | « Le plus proche de ce cahier des charges » (R-0.2), écrit dans `CLAUDE.md` |
| Test F1 : aucune différence avec des captures macOS 27 | Test D1 : différence vérifiée (§ 11) |
| Verre macOS 26 (ADR-0024) | Brume : teinte végétale, grain, liseré (§ 5.2) |
| Réfraction prévue (ADR-0024 § 2.7) | Pas de réfraction (R-4.4.1) |
| Traffic lights à couleurs décalées | Capsule monochrome, à gauche par défaut, menu de disposition (§ 4.1) |
| Fenêtre active : seuls les feux changent | Capsule pleine ou en contour, ombre et sélection propres (R-4.1.8) |
| Dock : grossissement, rebond, poof, éventail, point | Ligne d'horizon, Étagère en Brume ou Plein air ; trait proportionnel ; voile au survol ; attention sans saut (§ 4.2) |
| Effet Genie | Repli Grassfield (§ 4.3) |
| Inter « proche de SF Pro » partout | Inter pour le texte, Fraunces pour les titres (§ 5.3) |
| Arrondis mesurés sur macOS 27 | Conservés par décision (R-4.5.1) |
| Alias fontconfig des noms Apple | Retirés (R-4.6.2) |
| Source des tokens : « mesuré sur macOS » | Source : décision Grassfield (R-5.1.2) |
| Vert `#195E3F` (interface) et `#26763F` (marque) | Palette v2 : `#27723F` et `#52AE71` (R-5.5.1) |
| Fonds de papier chaud | Fonds végétaux (R-5.5.2) |
| Vocabulaire du français d'Apple | Lexique Grassfield (R-4.8.5) |
| Stages | Plateaux / Plateaus (R-4.8.2) |
| Bureaux « Bureau N » | Bureaux nommables et persistants (§ 6.4) |

## Annexe B : glossaire

- **Brume** : le matériau translucide de Grassfield (§ 5.2).
- **Ligne d'horizon** : la forme par défaut du Dock (la ligne de la fenêtre active est retirée, Q-44).
- **Plein air** : la forme du Dock sans étagère ni ligne, les icônes seules sur le fond d'écran (Q-58).
- **Capsule** : le groupe des contrôles de fenêtre (§ 4.1).
- **Pousse** : le mouvement d'ouverture (R-7.2). **Repli** : la réduction (§ 4.3).
- **Plateaux / Plateaus** : le mode qui groupe les fenêtres d'une tâche, anciennement Stages.
- **Le Fil** : l'historique des notifications. **Calme** : ne pas déranger et les modes de concentration, un seul mode (Q-42).
- **Deux reliefs** : le symbole de Grassfield, et le principe de profondeur à deux plans.
- **D1** : test de différence avec macOS (§ 11).
- **A2, P1 à P5, C1, Q1, Q3, R12** : tests et règles du dépôt (`docs/testing/gates.md`).

## Annexe C : documents et supports

| Support | Où | Rôle |
|---|---|---|
| Design system | `docs/design-system.md` | Toutes les valeurs, la Brume, les composants, le mouvement, les mots |
| Jetons | `ui/tokens/design-tokens.json`, `scripts/dev/apply-design-tokens.py` | Les 184 jetons du lot 1, vérifiés |
| Règles de travail | `CLAUDE.md` | Pour les personnes et les agents |
| Maquettes | canevas « Grassfield — interfaces complètes » (70 planches) | Illustration de chaque écran ; page « Preuves D1b » |
| Film | « Pousse, Repli et Vue d'ensemble » | Illustration du mouvement |
| Rapports | projet Grassfield : critique et plan qualité, preuves D1a et D1b, spec de mouvement, traçabilité des planches, lexique | Historique des décisions et des mesures |

---

**Fin du cahier des charges.** Toute décision de design importante doit pouvoir être justifiée par une règle numérotée de ce document.
