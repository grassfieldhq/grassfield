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
- **Décisions du 25 décembre 2026 (§ 13, Q-73 à Q-76)** : les dispositions personnalisées et les outils intégrés entrent dans la 1.0 (§ 6.14, lots 8 à 12 du § 12, ADR-0079).
- **Mises à jour du 26 décembre 2026** : deux règles suivent ce qui a été décidé et livré depuis. Le niveau Opaque est à 100 % (§ 5.2, Q-62 ; il était écrit à 0,97). « Quoi de neuf » est une alerte, son titre est en gras (R-5.3.2, § 6.11 ; il était écrit comme un titre de page).
- **Décisions des 24 et 26 décembre 2026 (§ 13)** : Q-61 à Q-65, Q-83 (Q-60 jusque-là) et Q-84 à Q-130, à confirmer.
- **Décisions des 25 et 26 décembre 2026 (§ 13, Q-66 à Q-72)** : Fichiers et Regard ont leurs règles (§ 6.13).
- **Décision du propriétaire du 26 décembre 2026 (§ 13, Q-141)** : le symbole de Grassfield est « Horizon » (§ 1). Il remplace « Deux reliefs », qui ne nomme plus que le principe de profondeur (§ 5.2).
- **Décisions du 26 décembre 2026 (§ 13, Q-77 à Q-82, Q-140)** : l'IA devient un composant du système avec les modèles de la personne, avant la 1.0 (§ 6.15, lot 13, ADR-0094).
- **Décisions du 27 décembre 2026 (§ 13)** : Q-143 à Q-147, le Store par ses catégories (ADR-0107), à confirmer.
- **27 décembre 2026** : la commande `grassland` (§ 6.17, § 13, Q-148 à Q-151).
- **Décisions du propriétaire du 27 décembre 2026 (§ 13, Q-152 à Q-160)** : la position juridique avant la 1.0 publique (ADR-0109). La revue D1c est fermée sans avocat (§ 11).
- **Décisions du propriétaire du 28 décembre 2026 (§ 13, Q-161 à Q-163)** : ce qu'est la 1.0, l'étude qui précède toute sortie d'Omarchy, et l'arrêt des nouveautés jusqu'à la 1.0 (§ 10, § 12).
- **Décisions du propriétaire du 28 décembre 2026 (§ 13, Q-164 et Q-165)** : la même fluidité sur batterie que sur secteur ; « Changer d'utilisateur… » dans le menu Grassfield (§ 6.8).
- **Décision du propriétaire du 29 décembre 2026 (§ 13, Q-166)** : les seuils du démarrage, d'un clic et de la batterie (§ 10).
- **Décision du propriétaire du 29 décembre 2026 (§ 13, Q-167)** : continuer sur le téléphone la page du navigateur de l'ordinateur (§ 6.16, R-6.16.9).
- **Décision du propriétaire du 29 décembre 2026 (§ 13, Q-168)** : appeler depuis l'ordinateur, avec son téléphone (§ 6.16, R-6.16.10).
- **Décisions du propriétaire du 30 décembre 2026 (§ 13, Q-170, Q-171 et Q-173)** : ce que fait le capot fermé, au choix de la personne (§ 6.14, R-6.14.13) ; la vitesse de charge en watts (§ 6.14, R-6.14.14) ; une app Téléphone, avec un clavier pour composer un numéro (§ 6.16, R-6.16.11).
- **Décision du propriétaire du 30 décembre 2026 (§ 13, Q-174)** : ses neuf idées entrent dans la même candidate que le capot, l'app Téléphone et la vitesse de charge. Chaque idée ajoute ses règles ici avec son code.
- **Décision du propriétaire du 30 décembre 2026 (§ 13, Q-175)** : les codes à usage unique dans l'app Mots de passe, dans la rc22.
- **Décision du propriétaire du 31 décembre 2026 (§ 13, Q-192, Q-195)** : José a un visage, qui bouge quand il se passe quelque chose, et sa propre page dans Réglages (§ 6.1, § 6.15, ADR-0128).
- **Décision du propriétaire du 2 janvier 2027 (§ 13, Q-196)** : les apps GTK, Qt, KDE et Flatpak prennent les formes de Grassfield, avant la 1.0 (ADR-0129, ADR-0130).
- **Décision du propriétaire du 2 janvier 2027 (§ 13, Q-197)** : des collines réalistes, par défaut partout, à la place du dessin (§ 9, ADR-0131).
- **Décisions du propriétaire du 2 janvier 2027 (§ 13, Q-201 et Q-202)** : la 1.0 est une image à installer, Grassfield OS, construite sur Omarchy, sans ses doublons (§ 6.10, § 10, § 12, lot 15, ADR-0133). Elles remplacent Q-161.
- **Décision du propriétaire du 31 décembre 2026 (§ 13, Q-188)** : quitter une app qui a plusieurs fenêtres le demande d'abord (§ 7, R-7.8), avant la 1.0.
- **30 décembre 2026** : les clés d'accès dans les navigateurs (§ 6.21, ADR-0117), une des neuf idées de Q-174.
- **30 décembre 2026** : les mots de passe d'un appareil à l'autre, par un fichier KeePass que la personne choisit (§ 6.20, R-6.20.7, ADR-0120), demandés avec Q-174.
- **Décisions du propriétaire du 30 décembre 2026 (§ 13, Q-176 et Q-177)** : Grassfield a sa propre police, **Grassfield Sans**, pour tout le système (§ 4.6, § 5.3, ADR-0121), et ses propres symboles, **Grassfield Glyphs** (§ 4.9, ADR-0122). Elles remplacent Fraunces, Inter et les anciens symboles partout où ce document les nommait.
- **Décision du propriétaire du 30 décembre 2026 (§ 13, Q-178)** : préparer l'IA à tous les niveaux du système avec les abonnements Claude et Codex de la personne, sans attendre les deux sociétés ; un refus désactive le service concerné.
- **Décision du propriétaire du 30 décembre 2026 (§ 13, Q-179)** : l'IA du système s'appelle « José » (§ 6.15).
- **Décision du propriétaire du 30 décembre 2026 (§ 13, Q-180)** : José entre en entier dans la 1.0, avec son panneau (§ 12, lot 14).
- **Décision du propriétaire du 30 décembre 2026 (§ 13, Q-181)** : José vit dans la barre de menus (§ 6.1, § 6.15).
- **Décisions du propriétaire du 30 décembre 2026 (§ 13, Q-182 à Q-186)** : la touche de José, et ce qui peut partir (§ 6.15, ADR-0123).
- **Décision du propriétaire du 31 décembre 2026 (§ 13, Q-187)** : trois parties de José sont allumées sans avoir atteint leur seuil (§ 6.15).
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

**Ancrage.** Les hauts plateaux des Grassfields, dans l'Ouest du Cameroun : des reliefs posés sur une même ligne, la brume du matin, l'herbe haute, la lumière qui la traverse. Le symbole « Horizon » (décision Q-141 ; il remplace « Deux reliefs », du 31 octobre 2026) en est la traduction.

**Caractère** (repris du kit de marque) : **calme, clair, accueillant, précis**. La voix est faite de phrases courtes et de bénéfices concrets, en français comme en anglais.

**Éléments de marque** (palette v2, décision Q-16) :

| Élément | Valeur |
|---|---|
| Symbole | « Horizon » (décision Q-141) : deux collines au-dessus de la ligne d'horizon, `branding/icons/symbolic/grassfield-logo*.svg` (marque du propriétaire, redistribuable non modifiée, Q-156) |
| Couleurs principales | Vert Grassfield `#27723F`, Vert lumière `#52AE71`, Encre `#0C1A15`, Forêt `#173C2B`, Surface claire `#F4F7F2`, Terre `#9B4A35` |
| Couleurs d'appoint | Or `#E7C87A`, Ocre `#836431`, Sauge `#6E967C`, Lichen `#A9BDB1`, Ardoise `#3E5A73`, Lac `#2F5878` |
| Brume | teinte claire `#E8F1E6`, teinte sombre `#17221C` |
| Typographie | Grassfield Sans, partout (`branding/type/`) |
| Sons | palette originale : meadow, dewdrop, reed, lantern, ember, thistle (`branding/sounds/grassfield/`) |
| Icônes | Grassfield Glyphs (`branding/glyphs/`), aucun asset Apple |

**Positionnement.** « La finition et la cohérence d'un Mac ; la puissance, la liberté et la modularité d'Arch et d'Omarchy ; un paysage qui lui est propre. »

**Règle d'or : familier dans les habitudes, différent dans la forme.**

- *Habitudes conservées* : barre de menus globale, Dock flottant centré en bas, contrôles de fenêtre en haut à gauche, recherche au clavier, raccourcis avec la touche Super (équivalent de ⌘), fenêtres flottantes par défaut, glisser-déposer, aperçu rapide d'un fichier avec la barre d'espace.
- *Formes propres à Grassfield* : contrôles de fenêtre, Dock, matériau, couleurs, typographie, symboles, animations, sons, vocabulaire.

**Trois signatures**, visibles sur toute capture :
- la **Brume** ;
- la **ligne d'horizon**, sous les icônes du Dock (la ligne de la fenêtre active est retirée, Q-44) ;
- **Grassfield Sans** et ses symboles (Q-176, Q-177).

---

## 2. Objectifs principaux

1. Une sensation de **qualité premium** dès les premières secondes.
2. Rester **familier** pour qui vient de macOS, par les habitudes et non par l'apparence. Dans le terminal, rester familier pour qui vient de Fedora (§ 6.17).
3. Une **identité visuelle et comportementale distinctive**, qui réduit le risque de trade dress et renforce la marque.
4. Tirer parti de Hyprland, Quickshell et Qt Quick : tiling discret, performance, modularité.
5. Rester **ouvert, modulaire et non dogmatique**.
6. **Sortir la 1.0 publique avec la nouvelle direction appliquée** et le test D1 réussi (§ 11).

---

## 3. Principes directeurs

| N° | Principe | Conséquence concrète |
|---|---|---|
| P-1 | **Cohérence avant tout** | Un seul design system (`Grassfield.Ui`, `docs/design-system.md`), des tokens stricts, aucun style ponctuel. |
| P-2 | **Inspiration ≠ copie** | On reprend une habitude, jamais une forme. Interdits : traffic lights, proportions mesurées sur macOS (sauf les arrondis, R-4.5.1), noms Apple pour ce qui est à Grassfield (R-4.8.6). |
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

- **R-4.3.1** Pas d'effet Genie : la fenêtre ne se tord pas. Elle **se ramasse en goutte** de Brume et rejoint son icône ou sa vignette (300 ms) ; elle en revient de même, retenue un instant par un fil qui lâche (350 ms). Une fenêtre qu'on ferme et dont l'app est dans le Dock y retourne aussi (Q-191, ADR-0126). Avec Réduire les animations, c'est un fondu de 100 ms au plus. Le **repli** (en bande autour de son milieu, 220 ms, puis vers l'icône, 330 ms ; à l'envers en 450 ms) reste un choix dans Réglages, et prend la place de la goutte là où elle ne peut pas être dessinée.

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

*Avant* : Inter pour le texte, choisie pour ses « métriques proches de SF Pro », et Fraunces pour les titres. fontconfig remplaçait par Inter les noms Apple (`SF Pro`, `-apple-system`, `BlinkMacSystemFont`, `.AppleSystemUIFont`).

- **R-4.6.1** **Une seule police pour tout le système : Grassfield Sans**, dessinée pour Grassfield (décision Q-176, ADR-0121) : textes, titres, horloge, menus, écran de verrouillage. Elle a son italique, son hébreu et son arabe. Inter reste installée, en secours, pour un caractère que Grassfield Sans n'a pas. **Grassfield Mono**, à chasse fixe, est installée et peut être choisie ; la police du Terminal et du code reste celle de la personne.
- **R-4.6.2** Aucun alias fontconfig ne porte un nom Apple. Les pages web qui demandent ces noms retombent sur `system-ui`, puis sur Grassfield Sans, par les règles génériques ; `tests/shell/fontconfig_session.sh` le vérifie.
- **R-4.6.3** Jamais de SF Pro, de SF Symbols, ni de clone de l'un ou l'autre. Aucun contour ni aucune mesure de Grassfield Sans ne vient d'une autre police ; ses fichiers sont ceux que ses sources produisent (`branding/type/`, `tests/ci/type_files.py`).

### 4.7 Sons et retours

- **R-4.7.1** Aucun son Apple. La palette Grassfield couvre :
  - les alertes : meadow par défaut, dewdrop, reed, lantern, ember, thistle ;
  - les événements : capture d'écran, vider la corbeille, retrait du Dock, branchement secteur, volume.

  Les gestes (pousse, repli, Vue d'ensemble) sont silencieux.

### 4.8 Nommage

- **R-4.8.1** Aucun nom Apple dans l'interface (déjà respecté, vérifié par `tests/ci/ui_names.py`), sauf le nom de l'appareil d'une personne (R-4.8.6).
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
- **R-4.9.2** Les symboles sont ceux de **Grassfield Glyphs**, dessinés pour Grassfield (décision Q-177, ADR-0122) : une grille de 24 unités, un trait de 1,75 à 24 px (deux graisses : 1,75 et 2,25), des bouts qui s'ouvrent à peine, comme les fûts de Grassfield Sans, et des points en losange. Chaque symbole est dessiné une fois et réutilisé partout ; il a un dessin calé sur les pixels pour chacune des trois tailles, 16, 20 et 24. Les fichiers sont ceux que ses sources produisent (`branding/glyphs/`, `tests/ci/icon_glyphs.py`). Les symboles de la capsule gardent leur dessin (R-4.1.3).
- **R-4.9.3** Les glyphes sont monochromes (couleur du texte ou accent). Sur une tuile, le glyphe blanc tient 3:1 aux deux bouts de son dégradé.

- **R-4.8.6** **Les produits des autres gardent leur nom** (décision Q-136). Quand l'interface parle d'un appareil ou d'un service qui n'est pas à nous, elle l'appelle par son vrai nom : iPhone, Android, WhatsApp, Messenger, KDE Connect. C'est une référence, dans une phrase : jamais le nom d'une fonction, d'une app ou d'un réglage de Grassfield, jamais un logo, jamais un nouvel identifiant interne.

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

- **R-5.3.1** **Une police, Grassfield Sans** (R-4.6.1). Son dessin suit la taille : petit, il est plus large, plus aéré et plus solide ; grand, plus serré et plus fin. Cet axe (taille optique, 9 à 72) remplace l'approche dynamique d'Inter, Inter Display et les axes de Fraunces.
- **R-5.3.2** **Titres** : les quatre tailles de titre servent pour :
  - l'horloge et l'écran de verrouillage ;
  - les titres de pages (Réglages, Store, À propos) ;
  - le premier démarrage ;
  - la marque.

  Elles ne sont jamais utilisées pour le texte courant, les menus, les contrôles, les tableaux, les alertes (« Quoi de neuf » en est une, § 6.11), la Recherche ou la barre de menus.
- **R-5.3.3** Ce que la police doit tenir :
  - licence OFL (Q-176) ;
  - police variable, chaque graisse étant celle qui a été dessinée (deux fichiers par style, ADR-0121) ;
  - français complet (accents, guillemets « », espaces fines) ;
  - chiffres tabulaires pour l'horloge ;
  - fichiers installés par Grassfield, pour tous les programmes de l'ordinateur.
- **R-5.3.4** Graisse des titres : 500 ; de l'horloge : 400. Ce sont des tokens. Les chiffres de l'horloge sont ceux à chasse fixe de la police.
- **R-5.3.5** Hiérarchie, tout en Grassfield Sans :

| Rôle | Taille / graisse |
|---|---|
| Grand titre | 44 / 500 |
| Titre de page | 34 / 500 |
| Petit titre | 26 / 500 |
| Horloge | 96 / 400 |
| Titre de fenêtre | 15 / 600 |
| En-tête | 13 / 600 |
| Texte, menus | 13 / 400 |
| Appel | 12 / 400 |
| Légende | 11 / 400 |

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
*Ajouté* : le symbole de **José**, à droite avec les éléments d'état ; son panneau s'ouvre dessous (§ 6.15, Q-181, Q-195).
*Change* : la barre est **transparente par défaut** (décision Q-19) : le texte et les glyphes suivent le ton du fond d'écran sous la barre. Quand une bande est nécessaire, c'est la Brume (classe barre) qui remplace le verre : réglage « Afficher l'arrière-plan de la barre des menus », fond d'écran sur lequel aucun des deux tons de texte ne tient 4,5:1, fenêtre plein écran, Réduire la transparence (bande opaque), Augmenter le contraste. **Une règle pour tous les écrans** (décision Q-45) : dès qu'un écran a besoin de la bande (fond d'écran trop chargé, fenêtre plein écran), la barre de chaque écran l'affiche ; seul le réglage choisi pour un écran précis reste propre à cet écran. Le nom du bureau s'affiche à droite ; les glyphes d'état sont redessinés sur la grille Grassfield (R-4.9.2) ; un mode compact suit les densités. Le plateau des icônes d'état d'apps tierces reste à construire.

### 6.2 Dock
Voir § 4.2. Réglages › Bureau et Dock regroupe :
- la forme du Dock (Ligne d'horizon, Étagère en Brume ou Plein air) ;
- sa position (en bas, à gauche, à droite) ;
- le masquage automatique ;
- les traits indicateurs de fenêtres.

### 6.3 Fenêtres
*Conservé* : fenêtres flottantes d'abord, avec tiling discret (ADR-0036) ; aperçu de tiling ; contrôles sur toutes les fenêtres via le plugin ; mode réduit sans plugin.
*Ajouté* : les dispositions personnalisées et les dispositions pendant le glisser (§ 6.14, R-6.14.2 à R-6.14.5).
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
*Conservé* : la Recherche (apps, réglages, calcul, fichiers, presse-papiers) et le périmètre fonctionnel de l'ADR-0067, sauf sa décision D-net, modifiée par Q-77 (§ 6.15).
*Change* : l'ADR-0067 visait « Spotlight de macOS 27 en structure et en apparence ». Elle est reprise : la structure est libre, l'apparence est Grassfield (Brume, en-têtes du § 5.3, vocabulaire du § 4.8).

### 6.7 Réglages rapides et Le Fil
*Conservé* : un panneau unifié, l'historique des notifications.
*Change* :
- disposition des modules et animations propres ;
- l'historique s'appelle **Le Fil** ;
- Ne pas déranger et les modes de Concentration deviennent un seul mode, **Calme** (Q-42) ;
- la ligne de titre et les piles de notifications calquées sur macOS 27 sont redessinées.

### 6.8 Écran de verrouillage et connexion
*Conservé intégralement côté sécurité* : `WlSessionLock`, PAM, revue de sécurité obligatoire pour tout changement, même visuel (R12).
*Change* : Brume (classe verrouillage), horloge du § 5.3, fond issu de la collection Grassfield. « Changer d'utilisateur » n'apparaît que s'il y a plusieurs comptes (comportement de `docs/specs/security.md`) ; il est aussi dans le menu Grassfield, où il verrouille d'abord la session (Q-165).

### 6.9 Panneau Apps
*Change* : le champ de recherche est dans le panneau, pas dans une capsule séparée au-dessus (ADR-0024). Le titre « Apps » est un titre de page (R-5.3.2).

### 6.10 Premier démarrage
L'assistant fait partie de l'image (Q-201, lot 15, ADR-0133), donc de la 1.0. L'installateur demande la langue, le clavier, le compte et le disque ; l'assistant s'ouvre à la première session et n'en redemande rien. La maquette en sept étapes sert de référence ; son ADR dit lesquelles restent.

### 6.11 Quoi de neuf
Après une mise à jour, une fenêtre présente les notes signées de `grassfield-notes.json` (ADR-0033), sous la forme d'une alerte (design-system § 12.17) : le symbole, le titre en gras, la version, trois nouveautés, « Continuer ». Si les notes sont absentes ou invalides, elle ne s'affiche pas.

### 6.12 Bureau et widgets
- Les icônes du bureau ont des libellés lisibles sur tout fond : sombres sur un fond clair, blancs sur un fond sombre, selon la luminance du fond.
- Les widgets sont en Brume (classe panneau), en trois tailles.
- Un widget répond là où il est (Q-174) : les tâches se cochent, le calendrier ouvre un jour, la batterie allume le mode économie d’énergie, la météo passe des heures aux jours suivants, le système en grande taille montre aussi le stockage et mène à Activité (R-6.19.9).
- Les widgets tiers ne sont pas dans la v1.

### 6.13 Fichiers et Regard

Fichiers est le gestionnaire de fichiers de la session. Regard montre un élément sans l'ouvrir. Le détail est dans `docs/specs/files.md` et `docs/specs/preview.md` ; le plan de travail, dans l'audit du 25 décembre 2026 (`docs/testing/files-audit-2026-12-25.md`).

*Conservé* : quatre vues, onglets, étiquettes, recherches enregistrées, feuilles de conflit, annulation, contrôle avant d'ouvrir un programme, aperçus bornés, panneaux Ouvrir et Enregistrer.
*Change* : les règles ci-dessous.

- **R-6.13.1** **La cible** (décision Q-66). Fichiers et Regard tiennent face aux meilleurs gestionnaires de fichiers dans l'usage de tous les jours. Ces gestionnaires servent à mesurer l'écart ; ils ne justifient aucune forme. Une fonction s'ajoute pour l'habitude qu'elle sert, et prend une forme Grassfield (R-0.4).
- **R-6.13.2** **Un seul gestionnaire répond** (décision Q-67). Dans une session Grassfield, un dossier ouvert ou un fichier montré par une autre app arrive dans Fichiers. L'adresse reçue vient d'une autre app : le fichier est montré, jamais ouvert ; une archive confiée à Fichiers y montre son contenu, comme un dossier (Q-119). La session Omarchy garde Folio.
- **R-6.13.3** **Rien ne se tait.** Une liste incomplète, un aperçu impossible, une action refusée ou arrêtée le disent là où la personne regarde, avec la raison et ce qu'elle peut faire. Une barre masquée par défaut ne porte jamais seule un message.
- **R-6.13.4** **La recherche trouve ce qui existe** (décision Q-68). L'index accélère, le parcours du disque complète : un fichier arrivé à l'instant est trouvé. L'index reste facultatif. La portée porte un nom exact. Fichiers et la Recherche du shell suivent la même règle.
- **R-6.13.5** **Regard répond à tout élément** : son contenu ; à défaut, le résumé d'un dossier ; à défaut, son icône, sa taille et un bouton au nom de l'app qui l'ouvre. Ce bouton passe par le contrôle de Fichiers avant ouverture.
- **R-6.13.6** **Un fichier reçu n'est pas de confiance.** Lire, montrer ou convertir un fichier est borné en temps et en mémoire. Un document bureautique est converti dans un processus isolé, sans réseau, après revue de sécurité (décision Q-69).
- **R-6.13.7** **Rien ne se perd.** Une copie survit à la fermeture de la fenêtre. Ce qui peut s'annuler s'annule ; ce qu'on remplace, ou ce qu'une annulation retire, va à la corbeille (Q-97, Q-124). Ce qui efface pour de bon demande d'abord, avec « Annuler » par défaut.
- **R-6.13.8** **Ce qu'on tient se compte.** Une sélection dit son nombre et sa taille, une image glissée dit combien d'éléments elle porte, et plusieurs éléments ont une fiche commune.
- **R-6.13.9** **Tout au clavier.** Taper un nom atteint le fichier, espaces compris. Chaque vue, chaque réglage et chaque action a son chemin sans souris, et chaque contrôle a un nom (R-8.2, R-8.3).
- **R-6.13.10** **La présentation appartient à la personne.** La vue, le tri, la taille des icônes, les colonnes et les largeurs se règlent, se retiennent par dossier et peuvent devenir le choix par défaut. Fenêtres et onglets se retrouvent au lancement.
- **R-6.13.11** **Chaque volume a sa place.** Une clé branchée apparaît, montée. Un volume verrouillé apparaît aussi, et demande son mot de passe. Tout volume monté qui n'est pas celui du système peut être démonté.
- **R-6.13.12** **Fichiers n'attend jamais.** Un disque, un serveur ou un dossier lent ne fige aucune fenêtre. Un dossier de 50 000 éléments est au repos en moins d'une seconde dans le banc de l'audit.
- **R-6.13.13** **Deux dossiers face à face** dans une même fenêtre, au choix de la personne, dans une forme propre à Grassfield (décision Q-70). La fenêtre à un seul dossier reste la forme par défaut.
- **R-6.13.14** **La forme.** Tout progrès et toute attente prennent la ligne d'horizon (Q-53). Un état (étiquette, Git, verrou, erreur) a un signe et un nom, jamais la couleur seule (R-8.4). Les mots sont ceux du § 4.8.

### 6.14 Dispositions et outils intégrés (Q-73 à Q-75, ADR-0079)

*Existant, conservé* : le menu de disposition de la capsule, les suggestions, les groupes de fenêtres, le bord partagé (ADR-0036) ; la Recherche, Regard, la capture de texte, le renommage par lot.

**Principe**
- **R-6.14.1** **Un outil vit là où on le cherche.** Il n'y a ni app ni page « outils », ni nouveau service en arrière-plan. Les fenêtres vont à la capsule, au menu Fenêtre et à Réglages › Fenêtres ; les fichiers à Fichiers ; les pixels à Capture ; le texte à la Recherche ; l'état de la machine aux Réglages rapides ; les touches à Réglages › Clavier. Chaque outil est aussi une commande de la Recherche. « Comme Windows » n'est pas plus une raison que « comme macOS ».

**Dispositions** (lot 8)
- **R-6.14.2** La personne crée ses dispositions dans un **éditeur** en plein écran : diviser une zone, fusionner deux zones, déplacer une séparation. Huit zones au plus. Les zones ne se recouvrent jamais et ne laissent pas de trou. Tout se fait aussi au clavier.
- **R-6.14.3** Une disposition est **active** par écran et par bureau. Changer une disposition replace ses fenêtres ; la supprimer n'en déplace aucune.
- **R-6.14.4** **Pendant le glisser**, deux gestes, chacun avec son réglage :
  - Maj affiche les zones de la disposition active ; la fenêtre prend la zone éclairée ;
  - près du haut de l'écran, un bandeau de Brume descend sous la barre de menus avec les dispositions en miniature. La barre de menus garde son rôle : y déposer la fenêtre remplit l'écran.
- **R-6.14.5** Quand un écran est rebranché, les fenêtres qui l'avaient quitté reprennent leur zone, sauf celles que la personne a déplacées depuis.

**Outils** (lots 9 à 12)
- **R-6.14.6** **Fichiers** : renommer par motif, convertir et redimensionner des images sans toucher aux originaux, nouveau document depuis un modèle, « Utilisé par… ».
- **R-6.14.7** **Capture** : pipette et règle, sur l'écran figé. **Recherche** : « Coller comme », sur la machine seulement. **Réglages › Moniteurs** : contraste et source d'un écran externe.
- **R-6.14.8** **Rester éveillé**, dans les Réglages rapides : pour une durée ou jusqu'à l'arrêt, toujours visible dans la barre de menus. Il n'empêche jamais un verrouillage demandé, ni le verrouillage avant la mise en veille (revue R12).
- **R-6.14.9** **Fenêtres** : garder au premier plan ; miniature vivante d'une fenêtre, qui montre sans recevoir les clics ; « Mise en place », un ensemble d'apps rouvert à ses places, qui ne garde ni titre, ni document, ni adresse.
- **R-6.14.10** **Présentation** : retrouver le pointeur, montrer les clics, annoter l'écran.
- **R-6.14.11** **Clavier** : raccourcis modifiables, touches de modification permutables, aide-mémoire des raccourcis (revue R12). Verrouiller, Arrêter une app et l'arrêt d'un enregistrement gardent toujours leur touche.
- **R-6.14.12** **Aucun outil ne lit toutes les frappes.** Pas de remappage libre des touches, pas de menu d'accents sur une touche tenue : la touche Compose est là pour les accents.
- **R-6.14.13** **Capot fermé** (Réglages › Batterie) : mettre en veille ou rester allumé, un choix sur batterie et un sur secteur. Tant que rien n'est choisi, le système décide comme avant et Réglages montre ce qu'il fait : la veille sur batterie, rester allumé sur secteur (Omarchy). La session se verrouille dans les deux cas. Sur batterie, un ordinateur resté allumé dort quand même après le délai d'inactivité choisi ; sur secteur, il reste allumé, sauf si la veille automatique y est permise. Débranché capot fermé, il dort, sauf si « Sur batterie » dit de rester allumé. Le choix ne vaut que pour la session affichée, pas pour l'écran de connexion. Avec un écran externe, rien ne change : l'ordinateur reste allumé et utilisable (Q-170).
- **R-6.14.14** **Vitesse de charge** : pendant la charge, la puissance qui entre dans la batterie, en watts entiers, dans le menu de la batterie (« En charge : 45 W ») et sur la ligne « Charge » de Réglages › Batterie. C'est la puissance reçue par la batterie, pas celle du chargeur. Une batterie qui ne la donne pas ne montre rien : jamais « 0 W » (Q-173).

### 6.15 Demander, Dire et Agir (ADR-0094)
Grassfield utilise les modèles et les agents que la personne a déjà : Ollama, Claude Code, Codex. Il n'en installe aucun et ne garde aucune clé. **Le modèle propose, seule la personne lance** (Q-81).
- **José** est le nom de l'IA du système (Q-179), le même dans toutes les langues : « Demander à José », « Dire à José ». José est « elle » et a un visage (Q-195, ADR-0128) : celui d'une femme africaine, un foulard sur la tête. Son symbole, une silhouette, est partout où un symbole la représente ; son portrait est en tête de son panneau, de sa page dans Réglages et de sa page dans l'Aide. Petite, parmi des commandes, elle est sur du ndop, l'étoffe des Grassfields ; quand elle a une page à elle, rien n'est derrière elle (Q-192). Elle bouge quand il se passe quelque chose : elle salue, écoute, cherche, fait un signe de tête quand la réponse est là. Au repos et en mouvement réduit, elle est immobile. C'est un visage, pas un personnage : jamais de phrase à la première personne ni d'humeur. Une réponse parlée, d'une voix de femme, est éteinte d'origine (lot 14). Son symbole est dans la barre de menus, et son panneau s'ouvre dessous, en Brume (Q-181) ; la ligne d'horizon y montre l'écoute, l'attente et la réponse prête, toujours avec un mot. **C'est José qui répond, partout** (Q-193) : ni son panneau, ni la Recherche, ni ses réponses ne nomment un modèle, une société ou un programme d'IA, et ne proposent d'en changer. Qui répond pour elle se choisit dans Réglages › José, et nulle part ailleurs. Un seul mot reste dans la conversation, parce qu'il parle de la personne et non du modèle : « Par Internet », sous son nom, quand une question quitte l'ordinateur. Un agent de la personne (Agir) garde son propre nom.
- **Ce qu'elle sait d'elle-même** (Q-194, ADR-0127) : une phrase est d'abord lue par des règles, en français et en anglais. Un minuteur, un rappel, une tâche, l'heure, une date, un calcul, la journée, la météo, ce qui a été manqué, l'endroit d'un réglage : elle le fait ou y répond aussitôt, sans modèle, et un bouton l'annule. Ce qu'elle ne fait jamais (éteindre, supprimer, fermer une fenêtre), elle le dit tout de suite.
- **Une seule forme de réponse** (Q-194) : quelques mots qui répondent, puis le détail, puis au plus un dessin du système (un minuteur, la journée, la météo, des lignes, un message). La même partout où elle répond.
- **Ce qui peut partir** (Q-183, Q-184) : un texte ou un document va à Claude ou à Codex si la personne a choisi le service dans Réglages, et après avoir été montré en entier. Ses messages, ses notifications et ses mémos restent sur l'ordinateur. Grassfield ne garde aucune clé d'API (Q-186).
- **Demander** : une ligne de la Recherche, ou le panneau de José (Super+Maj+Espace, Q-182). Un texte part, un texte revient. Il n'est jamais lu comme une action. Une question peut en suivre une autre ; la conversation reste en mémoire.
- **Dire** : la personne écrit ce qu'elle veut (« mode travail : sombre, Calme, Fichiers à gauche »). Le modèle choisit dans une liste fermée, Grassfield vérifie et affiche les actions (sauf celles qu'une règle a comprises, Q-194), Retour les exécute, **Tout annuler** les défait. Ce qui ne s'annule pas est signalé avant Retour. Le seuil est de 95 bonnes actions sur 100. Le propriétaire a allumé trois parties qui ne l'ont pas atteint (Q-187) : Dire avec Claude ou Codex (jamais mesuré), les actions dans les apps Grassfield, et les menus de l'app active. La personne lit toujours la liste avant de lancer.
- **Pourquoi** : « pourquoi ça rame ? ». Un diagnostic mesuré, qui marche sans modèle ; un modèle de l'ordinateur peut le mettre en mots.
- **Un texte ou une zone de l'écran** : la personne le choisit, il est montré avant l'envoi. Jamais de lecture continue de l'écran, jamais d'écoute permanente.
- **Retenir** (Q-194) : ce que la personne lui dit de retenir, et rien d'autre, dans un fichier de l'ordinateur ; elle le montre en entier sur demande, et chaque ligne s'oublie. Cela ne va qu'à un modèle de l'ordinateur.
- **Garder** : une demande réussie devient une commande avec son raccourci, qui marche ensuite sans modèle. **Retrouver** : un fichier par son contenu, sa date et son type.
- **Les menus de l'app active** se cherchent dans la Recherche. Dire peut en proposer un, avec un modèle de l'ordinateur seulement, joint par Ollama lui-même : les menus peuvent nommer des documents. Allumé par décision du propriétaire (Q-187) avec 67 bonnes réponses sur 100.
- **Agir** : un agent lancé par la personne pilote Grassfield par une liste fermée de commandes (apparence, son, Calme, Éclairage nocturne, fenêtres).
- D'origine, José répond avec un modèle de l'ordinateur : **rien ne part vers un service avant que la personne le choisisse** dans Réglages › José, qui dit alors à quelle société va la question et ce qui part avec elle. Un seul répond à la fois. S'il ne peut pas, personne ne répond à sa place : José le dit, avec un bouton vers Réglages. La ligne de la Recherche dit « Sur cet ordinateur » ou « Par Internet », et le texte est visible avant l'envoi (Q-193).
- Demander à Claude ou à Codex est fusionné **sans attendre la réponse de la revue juridique** (Q-140). La revue est fermée (Q-155) et les deux services restent (Q-157) ; la question est posée par écrit à chaque société, et un non retire le sien.
- Avant un premier changement par un agent, **Grassfield demande lui-même** l'accord de la personne. L'accord vaut une fois ou jusqu'à la fin de la connexion, jamais pour toujours.
- Jamais proposés, par un modèle ou par un agent : alimentation, corbeille, suppression, envoi, changement du réseau, scripts, presse-papiers. Un message à quelqu'un est préparé et montré ; seul le bouton Envoyer l'envoie, jamais Retour, une voix ou un modèle (Q-194). Un agent ne reçoit pas non plus les menus des apps ni les titres de fenêtres.
- Tout ce qui ne demande pas de modèle marche sans modèle : les commandes, Tout annuler, le diagnostic, les commandes gardées, les menus, la recherche par contenu.
- Forme : la Brume, et la ligne d'horizon pour l'attente (Q-53). Ni étincelles, ni dégradé arc-en-ciel, ni personnage.

### 6.16 Connect

Décisions Q-131 à Q-139, ADR-0103.

- **R-6.16.1** Grassfield Connect relie l'ordinateur aux téléphones et aux autres ordinateurs de la personne : presse-papiers, fichiers, notifications, appels, reprise d'une session de travail. Sans compte, sans nuage : rien ne quitte ses appareils.
- **R-6.16.2** Il parle des protocoles ouverts que les autres systèmes connaissent déjà ; Grassfield dessine toute l'interface.
- **R-6.16.3** Il est désactivé par défaut. Désactivé, il ne coûte ni processus, ni mémoire, ni port ouvert.
- **R-6.16.4** Chaque appareil a ses permissions. Ce qui agit sur l'ordinateur (pointeur, clavier, commandes) est fermé jusqu'à ce que la personne l'ouvre.
- **R-6.16.5** Un mot de passe copié ne part jamais vers un autre appareil.
- **R-6.16.6** L'interface dit ce qu'un appareil ne sait pas faire, au lieu de le laisser découvrir.
- **R-6.16.7** On répond à un message du téléphone **dans la bulle**, sans ouvrir de fenêtre, dès que l'app du téléphone le permet. Quand elle ne le permet pas, aucun champ n'apparaît.
- **R-6.16.8** Ajouter un téléphone se fait sans connaître le nom d'aucune app : trois étapes dessinées, un code que l'appareil photo lit, et le téléphone qui apparaît sous les étapes dès qu'il est trouvé. Les dessins sont ceux de Grassfield, jamais l'écran d'un fabricant.
- **R-6.16.9** **Une page se continue sur l'autre appareil**, dans les deux sens et avec le navigateur que la personne a choisi de chaque côté (Q-167, ADR-0110). Une page à la fois, sur une commande : rien n'est lu avant, rien n'est noté. La page que le navigateur dit privée reste où elle est, et la personne le sait.
- **R-6.16.10** **On appelle depuis l'ordinateur, avec son téléphone** : un nom ou un numéro dans la recherche, ou la personne d'une conversation de Messages (Q-168, ADR-0111). Rien n'appelle par surprise : Entrée ne lance un appel que si la personne l'a demandé par un mot (« appeler Ewa ») ou l'a choisi. Seul un numéro part, jamais un code. L'appel se voit dans la barre de menus dès que le téléphone l'annonce, et son son vient ici.
- **R-6.16.11** **Une app Téléphone** compose un numéro, avec ses touches ou le clavier, ou trouve un contact par son nom, et le téléphone relié appelle. L'appel lui-même est dans la barre de menus, comme tous les autres. Elle ne garde aucune liste d'appels. Les codes en `*` et `#`, qui changent les réglages d'une ligne, se tapent sur le téléphone (Q-171, ADR-0112).

### 6.17 Les logiciels depuis le terminal : `grassland` (ADR-0108)

*Ajouté* : une seule commande pour chercher, installer, mettre à jour et supprimer, quelle que soit la source. Le détail est dans `docs/specs/grassland.md`.

- **R-6.17.1** **Les gestes de `dnf`.** Qui vient de Fedora garde ses mots, ses options et ses questions. Aucune commande de `dnf` ne répond « commande inconnue » : ce que le système fait autrement est expliqué, avec la commande à taper.
- **R-6.17.2** **La source se voit et se choisit.** Chaque source dit sa version, sa taille et ce qu'il faut savoir. Une seule est recommandée. Deux copies ne sont la même app que par leur identifiant, jamais par leur nom seul.
- **R-6.17.3** **Tous les paquets des dépôts configurés** s'installent, pas seulement les apps.
- **R-6.17.4** **L'AUR n'est jamais choisi à la place de la personne** : éteint d'origine, jamais recommandé, jamais pris par `-y`, et chaque installation se confirme.
- **R-6.17.5** **Le système reste entier.** Aucune mise à jour partielle ; les paquets du système, d'Omarchy et de Grassfield ne se suppriment pas.
- **R-6.17.6** **Rien ne change sans un oui**, après un plan lisible. Ce qui est annulable s'annule ; ce qui ne l'est pas le dit avant.
- **R-6.17.7** **Les mots de Fedora mènent au bon paquet** (`httpd` donne `apache`), et la commande dit toujours ce qu'elle a compris.
- **R-6.17.8** **Un seul moteur** : la commande et le Store partagent leurs sources, leurs réglages et leurs vérifications.
- **R-6.17.9** **Rien hors de la session Grassfield** : l'aide pour une commande absente et la réponse à `dnf` ne touchent pas à la session Omarchy.
- **R-6.17.10** La forme suit les règles communes : français complet, aucune information par la couleur seule, la ligne d'horizon pour la progression, toujours avec un nombre.

### 6.18 Les profils et les groupes de travail (ADR-0115)

*Ajouté* (Q-174) : l'ordinateur prend la forme de ce qu'on fait, et la rend ensuite. Le détail est dans `docs/specs/profiles.md`.

- **R-6.18.1** **Un profil change plusieurs choses d'un coup** : Calme et les apps qu'il laisse passer, l'apparence, le fond d'écran, le Dock, « Rester éveillé », les fenêtres par groupe de travail, une Mise en place. Quatre sont fournis : Travail, Développement, Réunion, Personnel. On en ajoute et on les change dans Réglages › Profils ; on en choisit un dans les Réglages rapides ou la recherche.
- **R-6.18.2** **Tout revient à la fin.** Ce que la personne a changé pendant le profil est son choix et reste. Le Dock arrangé pendant un profil appartient au profil.
- **R-6.18.3** **Il peut démarrer seul**, si la personne le demande pour ce profil : à des heures, sur un réseau, quand la caméra sert, pendant une réunion de l'agenda. Aucun ne démarre seul d'origine.
- **R-6.18.4** **La personne a le dernier mot.** Un profil qu'elle éteint ne revient pas tant que dure ce qui l'avait lancé. Démarré seul, il n'ouvre aucune app et ne déplace aucune fenêtre déjà là.
- **R-6.18.5** Rien ne commence ni ne finit quand la session est verrouillée.
- **R-6.18.6** **Les fenêtres par groupe de travail.** Une nouvelle fenêtre s'ouvre sur le bureau de son groupe : Développement, Administration, Communication, Recherche, Création, Loisirs. Éteint d'origine. Ce bureau naît avec la première fenêtre et part avec la dernière, sauf si la personne l'a renommé.
- **R-6.18.7** **La règle se lit et se corrige.** Le groupe vient de ce que l'app dit d'elle-même ; le choix de la personne passe devant (Réglages › Fenêtres). Une app sans groupe reste où elle s'ouvre. Aucun titre ni contenu n'est lu.
- **R-6.18.8** **Une fois pour toutes les fenêtres** : la recherche a « Trier les fenêtres par groupe de travail », et l'annule.

### 6.19 Agenda, tâches et point du jour (ADR-0113, ADR-0116)

*Ajouté* (Q-174) : les événements de la personne, là où elle les a déjà. Le détail est dans `docs/specs/agenda.md`, `docs/specs/tasks.md` et `docs/specs/day.md`.

- **R-6.19.1** **Grassfield lit, il n'écrit pas.** Un événement se crée et se change dans l'app de son calendrier.
- **R-6.19.2** **Éteint d'origine.** Sans compte, rien ne tourne et aucun serveur n'est interrogé. Il n'y a jamais de service en attente : un programme lit, répond et se termine.
- **R-6.19.3** **Chacun garde son calendrier** : Google, iCloud, Nextcloud, Outlook, un autre serveur, une adresse ou un fichier. L'interface dit, pour chacun, quoi saisir et où le trouver.
- **R-6.19.4** **Un mot de passe ne va qu'au serveur que la personne a nommé**, toujours chiffré. Lui et l'adresse secrète d'un calendrier sont dans le Coffre, et nulle part ailleurs.
- **R-6.19.5** **On garde le moins possible** : le titre, le lieu, l'heure, la réponse de la personne et l'adresse de la réunion, pour les calendriers cochés. Jamais la description, ni les adresses des autres.
- **R-6.19.6** **Une panne ne vide rien.** Les derniers événements restent, avec l'heure de leur lecture, et la page dit ce qui ne va pas et quoi faire.
- **R-6.19.7** **Rien ne surprend** : une lecture que personne n'a demandée ne fait jamais demander le Coffre, et n'insiste pas avec un mot de passe refusé.
- **R-6.19.8** On ne propose de rejoindre une réunion que par un service connu : n'importe qui peut envoyer une invitation.
- **R-6.19.9** **Les tâches sont à la personne**, sur cet ordinateur seulement : dans la recherche (« tâche appeler Awa demain »), sur le bureau, dans le Fil. On les coche, on les ajoute et on les change là où on les voit. Un jour peut leur être donné ; aucune n'expire. Un widget agit par ses propres commandes et ouvre le reste dans une petite fenêtre au même endroit ; le calendrier montre les jours occupés et ouvre un jour.
- **R-6.19.10** **Le point du jour** (ADR-0116) dit l'essentiel en quelques phrases : la réunion en cours, ce qui vient, les tâches qui pressent, la météo si la personne l'affiche déjà ; le soir, ce qui est fait et comment commence demain. Une carte en haut du Fil, qu'on replie jusqu'au lendemain. Sans rien à dire, elle n'est pas là.
- **R-6.19.11** **Des règles l'écrivent**, sur cet ordinateur. Il ne demande rien de plus que ce que la personne a déjà donné, et n'invente rien.
- **R-6.19.12** **Un modèle de cet ordinateur peut le dire en peu de mots**, seulement quand la personne le demande, depuis la vue qui montre le texte entier. Jamais de lui-même, jamais par un service d'Internet.
- **R-6.19.13** **Les avis sont peu nombreux** : un par matin si la personne le veut (éteint d'origine), un avant chaque événement (dix minutes, réglable, ou jamais), avec « Rejoindre » pour une réunion. Calme les retient comme les autres.

### 6.20 Mots de passe (ADR-0114, ADR-0125)

*Ajouté* : une app pour voir, corriger, créer et transporter les mots de passe que Sanaga enregistre et remplit. Ils sont et restent dans le Coffre. Le détail est dans `docs/specs/passwords.md`.

- **R-6.20.1** **Une seule place : le Coffre.** L'app ne garde rien à elle : ce qu'on y ajoute ou modifie est ce que Sanaga remplit, et ce que Sanaga enregistre y paraît. Seuls les mots de passe des sites et des emplacements réseau, et les codes à usage unique (R-6.20.10), sont listés ; les secrets propres à Sanaga et ceux des autres apps ne le sont jamais.
- **R-6.20.2** **Rien ne se montre sans une confirmation.** Afficher, copier, modifier ou exporter un mot de passe demande d'abord le mot de passe de la session, dans la feuille d'authentification de Grassfield. L'app ne le voit pas. Un export a sa propre question, posée à chaque fois, qui dit que c'en est un ; le fichier partagé entre appareils (R-6.20.7) a la sienne, posée à chaque fois elle aussi : pour l'activer, l'arrêter ou voir le mot de passe de ce fichier. La clé d'un code à usage unique (R-6.20.13) a la sienne aussi, à chaque fois. Un oui donné à l'une de ces questions ne vaut pour aucune autre. Refusée, fermée ou impossible, la confirmation ne donne rien, et la fenêtre le dit.
- **R-6.20.3** **Affiché peu de temps.** Trente secondes au plus, et jamais dans une fenêtre qui n'a plus le clavier ni dans une session verrouillée. La copie est marquée pour que l'historique ne la garde pas, et quitte le presse-papiers après une minute.
- **R-6.20.4** **La liste ne contient aucun mot de passe ni aucune clé**, et la fenêtre est noire dans une capture ou un partage d'écran.
- **R-6.20.5** **Un générateur** propose un mot de passe : une longueur, des symboles ou non, le hasard du système.
- **R-6.20.6** **Facile à deviner, utilisé pour plusieurs sites** : l'app le dit quand on le lui demande, après la confirmation, par un calcul fait ici, jamais écrit et jamais envoyé.
- **R-6.20.7** **Aucun réseau.** Ni icône de site, ni recherche de fuite, ni synchronisation cachée, ni serveur à nous. D'un appareil à l'autre, les mots de passe des sites passent par **un fichier KeePass que la personne choisit**, dans un dossier que ses propres programmes transportent déjà. Désactivé au départ ; l'activer comme l'arrêter demande la confirmation. Rien de ce qu'une autre app a mis dans ce fichier n'est perdu, une version remplacée reste dans son historique, et une disparition en nombre attend une réponse. Un Coffre refait ou une version plus ancienne du fichier remise à sa place n'effacent rien, et ce qu'un navigateur enregistre pendant ce temps reste. Fermée, l'app ne regarde ce fichier que dans une session ouverte, sans jamais rien demander (ADR-0120).
- **R-6.20.8** **Importer** un fichier CSV d'un navigateur ou de Bitwarden montre d'abord ce qui sera ajouté, modifié ou laissé, puis propose de mettre à la corbeille ce fichier, qui contient les mots de passe en clair. **Exporter** le dit avant d'écrire.
- **R-6.20.9** **Une liste vide dit comment elle se remplit**, et un Coffre verrouillé s'ouvre par un seul bouton.
- **R-6.20.10** **Les codes à usage unique** (Q-175) : l'app donne le code que beaucoup de sites demandent après le mot de passe, à la place d'une app d'authentification. Un compte dont le mot de passe n'est pas ici peut avoir le sien. La clé est dans le Coffre, à part du mot de passe : Sanaga ne la voit pas. Seuls les codes qui changent avec l'heure sont gardés ; un autre genre est refusé, et la fenêtre dit pourquoi.
- **R-6.20.11** **Trois façons d'en ajouter un** : taper ou coller la clé, coller l'adresse, donner une image du QR code. La fenêtre montre alors le code du moment, à comparer ou à taper sur le site, et rien n'est gardé avant que la personne le dise. Une clé déjà là n'est jamais remplacée sans elle. Le code d'export de Google Authenticator est lu aussi : ses comptes se montrent comme un import, ligne par ligne.
- **R-6.20.12** **Un code se voit comme un mot de passe** : la même confirmation, la même durée, la même copie. Il change de lui-même, et le temps qui lui reste se lit autrement que par une couleur.
- **R-6.20.13** **Une porte de sortie.** La clé de chaque code peut être montrée, en QR code et en lettres, pour l'avoir aussi sur un autre appareil. L'import lit les codes des autres gestionnaires ; l'export ne les écrit pas, et le dit. La fenêtre rappelle de garder ailleurs les codes de secours du site.
- **R-6.20.14** **Un code suit son mot de passe, et ne disparaît jamais en silence** : supprimer l'un avec l'autre se dit dans la question ; un mot de passe qui part autrement laisse son code seul dans la liste. Dans cette version, les codes ne vont pas d'un appareil à l'autre, et la fenêtre le dit là où cela compte.

### 6.21 Clés d'accès (ADR-0117)

*Ajouté* (Q-174) : se connecter à un site avec une clé d'accès (« passkey ») à la place d'un mot de passe, dans Chromium, Firefox et les navigateurs qui en viennent. Le détail est dans `docs/specs/passkeys.md`.

- **R-6.21.1** **Désactivé par défaut.** Désactivé, il n'y a ni processus, ni appareil, ni mémoire prise.
- **R-6.21.2** **Rien à installer dans le navigateur.** Grassfield se présente à lui comme une clé de sécurité, et ne peut se présenter comme rien d'autre : ni clavier, ni souris.
- **R-6.21.3** **Les clés sont dans le Coffre**, et seulement là. Aucune n'est montrée, écrite ailleurs ou envoyée.
- **R-6.21.4** **Chaque création et chaque connexion se demandent**, puis se prouvent : la fenêtre dit le site et le compte, et la personne donne son mot de passe ou son empreinte. Rien n'est gardé pour la fois suivante.
- **R-6.21.5** **Sans oui, rien n'est signé** : session verrouillée, fenêtre fermée, preuve refusée, temps écoulé.
- **R-6.21.6** **Le site se lit en entier**, tel que le navigateur le nomme. Une lettre d'un autre alphabet se voit. Ce qu'un site écrit n'est que du texte.
- **R-6.21.7** **Une seule question à la fois.** Une demande qui se répète après des refus attend, de plus en plus longtemps.
- **R-6.21.8** **Un site n'apprend pas ce que la personne n'a pas vu** : qu'une clé d'accès existe ici se dit au site après la personne, jamais avant.
- **R-6.21.9** **La personne reste maîtresse de ses clés** : elle les voit, les nomme et les oublie. Grassfield dit ce que perdre l'ordinateur ferait perdre, et conseille un autre moyen de connexion.
- **R-6.21.10** Une vraie clé de sécurité ou le téléphone restent utilisables à côté.

### 6.23 Écran sans fil (ADR-0118)

*Ajouté* (Q-174) : montrer l'image de l'ordinateur sur un téléviseur, sans câble. Le détail est dans `docs/specs/wireless-display.md`.

- **R-6.23.1** **Étendre ou recopier.** On choisit un téléviseur dans une liste, puis ce qu'il montre : un écran de plus, à droite des autres, ou l'image de l'écran qu'on regarde. Seuls les appareils capables de montrer un écran sont dans la liste.
- **R-6.23.2** **Éteint, rien ne tourne** : ni recherche sur le réseau, ni port, ni programme. On ne cherche que panneau ouvert ; un programme ne travaille que pendant une connexion.
- **R-6.23.3** **Tout est rendu à la fin** : demandée, ratée, téléviseur éteint, programme en panne, shell relancé, session fermée. L'écran de plus disparaît, et ses fenêtres reviennent sur les autres.
- **R-6.23.4** **Un seul clic suffit, et il ne vaut qu'une fois.** L'écran choisi dans notre panneau n'est pas redemandé par la fenêtre de partage. Au moindre doute sur qui demande, cette fenêtre s'ouvre et attend la personne.
- **R-6.23.5** **On le voit tant que cela dure** : l'indicateur de partage et l'activité en cours de la barre des menus, avec « Déconnecter ».
- **R-6.23.6** **Des mots honnêtes** : l'image arrive avec un peu de retard ; c'est fait pour un film ou des diapositives, pas pour un jeu. Un échec dit pourquoi, et quoi faire.
- **R-6.23.7** **Le programme qui parle aux téléviseurs s'installe si on le veut**, depuis Réglages, comme les autres programmes facultatifs. Il est derrière un seul service, pour qu'on puisse en changer.
- **R-6.23.8** Grassfield n'ouvre pas le pare-feu de lui-même : quand un téléviseur AirPlay en a besoin, le panneau dit quels ports ouvrir, au réseau local seulement.
- **R-6.23.9** Miracast attend un essai sur de vrais appareils ; il viendra derrière le même service.

### 6.24 Le téléphone comme caméra (ADR-0119)

*Ajouté* (Q-174) : la caméra du téléphone sert de webcam, de seconde caméra ou de numériseur de documents. Le détail est dans `docs/specs/phone-camera.md`.

- **R-6.24.1** **N'importe quel téléphone qui a un navigateur**, iPhone compris, sans rien installer : l'ordinateur montre un code, le téléphone ouvre la page que l'ordinateur sert lui-même. Un téléphone déjà associé dans Connect la reçoit d'un clic.
- **R-6.24.2** **Rien ne quitte le réseau de la maison.** Les images vont du téléphone à l'ordinateur, chiffrées, sans service entre les deux.
- **R-6.24.3** **Rien n'écoute quand ce n'est pas utilisé.** Le programme commence à la demande de la personne et finit seul. Le verrouillage l'arrête, et rien ne commence dans une session verrouillée.
- **R-6.24.4** **Un code, un téléphone, quelques minutes.** Sans le code, l'ordinateur ne montre rien et ne prend rien.
- **R-6.24.5** **On dit d'avance ce que le téléphone dira** : il ne connaît pas cet ordinateur et avertit une fois. Le panneau l'explique avec les mots de l'iPhone et d'Android, et conseille un réseau de confiance.
- **R-6.24.6** **Une caméra parmi les autres**, à côté de celle de l'ordinateur, sous un nom clair. Quand toutes les apps ne la voient pas, le panneau le dit et donne ce qu'il faut faire une fois.
- **R-6.24.7** **Ce qui est allumé se voit** : la barre des menus le montre avec « Arrêter », et le téléphone aussi. L'écran du téléphone n'envoie rien avant que la personne démarre la caméra.
- **R-6.24.8** **Les images de la caméra ne sont jamais enregistrées.** Les documents vont dans Téléchargements, en un PDF ou en images, sous un nom nouveau, sans remplacer un fichier ; un avis les montre. Le lieu écrit dans une photo n'y arrive pas.
- **R-6.24.9** **Pas de redressement ici** : l'outil de numérisation du téléphone le fait, et la page accepte son fichier.

---

## 7. Comportements et interactions

- **R-7.1** Les animations sont fluides mais **jamais gratuites**. Chacune sert à comprendre ou à faire plaisir.
- **R-7.2** **Mouvement signature, la « pousse »** : la fenêtre croît depuis l'origine de l'action, monte, dépasse de 2 à 3 % et se pose (350 ms, ressort doux). Une fenêtre lancée depuis le Dock sort de son icône en goutte (R-4.3.1), et la capsule « En cours » tombe de la barre de même ; rien d'autre ne prend cette forme (Q-190). Les courbes et durées sont en tokens ; les animations gardent leur vitesse quand leur cible change (ADR-0059).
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
- **R-7.8** **Une seule touche ne ferme pas plusieurs fenêtres sans le dire.** Quitter une app qui en a plusieurs le demande d'abord, avec leur nombre et leurs noms, d'où que vienne l'ordre : Super+Q, le menu de l'app, celui du Dock ou le sélecteur d'apps. Retour quitte, Échap annule. Une fenêtre seule se ferme tout de suite (Q-188).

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
- Aucun asset Apple, et aucun nom Apple pour ce qui est à Grassfield (R-4.8.6).
- Le kit de marque passe à la palette v2 et à Grassfield Sans (Q-176).
- La collection de fonds d'écran fait une place aux paysages des hauts plateaux (images commandées ou sous licence compatible, provenance dans `branding/LICENSES.md`).
- Le fond d'écran par défaut montre les collines de Grassfield comme un lieu réel, aux quatre heures du jour et dans les deux apparences. Ses images sont calculées par le projet, sans photographie, ni modèle, ni texture d'ailleurs (Q-197, ADR-0131).

---

## 10. Contraintes techniques et non-objectifs

**Contraintes**
- Construit pour Omarchy 4 : Hyprland 0.56.x ou 0.57.x (configuration en Lua), Quickshell 0.3.x, Qt 6.11.
- La 1.0 est une image à installer, Grassfield OS, sur une base Omarchy que l'on ne modifie pas (Q-201, ADR-0133). Elle ne propose pas la session Omarchy.
- Sur un Omarchy existant, session séparée : rien n'est modifié dans Omarchy, qui reste choisissable à la connexion. Seule exception : l'option « Accorder l'apparence », désactivée par défaut et expliquée dans Réglages, applique le thème et le fond de Grassfield à la session Omarchy quand la personne la choisit (Q-29).
- Plugin compositeur optionnel, avec un mode réduit annoncé.
- Performance : tests P1 (CPU au repos), P2 (mémoire), P3 (images à l'heure), inchangés ; P5 (du lancement du shell à la barre de menus et au Dock utilisables). Seuils de P5 : 4 s sur secteur, 6 s sur batterie en économie d'énergie ; le temps total depuis l'ouverture de session reste affiché (OD-1, Q-166 ; ADR-0006). Du clic à l'affichage : 95 % des ouvertures d'Apps et de la recherche en 300 ms, sur secteur comme sur batterie (Q-166).
- Code maintenable et documenté. Les ADR existantes sont respectées, **sauf les points remplacés par l'ADR-0068**. Les règles de travail sont dans `CLAUDE.md`.

**Non-objectifs**
- Copier macOS au pixel près, ou s'en rapprocher par mesure.
- Devenir un clone d'Elementary OS, de Deepin, de GNOME ou de Windows.
- Sacrifier la puissance de Linux au nom de la simplicité.
- Ajouter de la complexité visuelle inutile.
- **Pour la 1.0** :
  - le contrôle parental (décision Q-15 : après la 1.0) ;
  - les widgets tiers ;
  - le SDK et les extensions (décision Q-161 : après la 1.0) ; l'image, son installateur et son assistant y entrent (Q-201) ;
  - l'indépendance vis-à-vis d'Omarchy (décisions Q-162 et Q-201) : après la 1.0, une étude de coût d'abord, aucun code avant la réponse du propriétaire ;
  - cinq outils sans place ici (décision Q-75) : un éditeur de registre, un éditeur du fichier hosts, un éditeur de variables d'environnement, les suggestions de paquets dans le terminal, le partage du clavier et de la souris entre ordinateurs. Le lot C6 de Connect (§ 6.16, ADR-0103) apporte ce dernier depuis, éteint d'origine et permis appareil par appareil : *à confirmer par le propriétaire*.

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
- **D1c, revue juridique** avant toute sortie publique, sur la nouvelle direction. **Fermée le 27 décembre 2026 sans avocat**, par décision du propriétaire (Q-155, ADR-0109).

**Point d'attention.** Avec un Dock centré en bas, des contrôles en haut à gauche, les arrondis de macOS 27, des icônes en carré arrondi et une Vue d'ensemble à la disposition conservée, la silhouette reste celle d'un Mac. Le test D1b repose donc sur les formes : la capsule, la ligne d'horizon du Dock, la Brume, les couleurs, Grassfield Sans, ses symboles et les mots.
- Un **premier D1b est passé à la fin du lot 3**, sur les captures du bureau et d'une fenêtre d'app. S'il échoue, les formes sont reprises avant de continuer.
- D1b se juge sur la forme du Dock par défaut, la Ligne d'horizon. L'Étagère en Brume, plus proche du Mac, et le Plein air sont testés aussi, et leurs résultats sont joints au dossier juridique (`docs/legal/d1c-review-packet.md`).
- Si la Vue d'ensemble fait échouer D1b, sa disposition est rouverte (§ 13, Q-13).

**Tests conservés** : A2 (contraste), P1 à P5 (performance), sécurité (R12), C1 (stabilité sur longue durée), Q1 et Q3 (qualité du code).

---

## 12. Plan : tout avant la 1.0 publique

La 1.0 publique attend la fin du changement de direction, les dispositions et outils intégrés (lots 8 à 12, décision Q-73) et un test D1 réussi. Une pull request par lot, sauf découpage écrit dans l'ADR du lot, avec `just check`, `just test` et `just shot`.

| Lot | Contenu | Sortie |
|---|---|---|
| 0 | ADR-0068 acceptée ; ce cahier, `docs/design-system.md` et `CLAUDE.md` versés ; section « Design rules » de `CONTRIBUTING.md` remplacée ; modèle de pull request avec les règles R-x ; ADR-0067 reprise ; décisions ID-1 à ID-21 revues ; gel des travaux de parité ; `f1-reference-gaps.md` marqué historique | Documents et instructions des agents |
| 1 | Fondations :<br>• fusion de `design-tokens.json` ;<br>• test de provenance ;<br>• test D1a étendu à tous les tokens et à la liste HIG ;<br>• primitives d'espacement (24, 32) ;<br>• mécanisme de densité ;<br>• Fraunces intégrée et empaquetée (R-5.3.3) ;<br>• prototype de Brume avec grain sur une surface, mesuré (P3 sur trois profils, A2) ;<br>• tests épinglés mis à jour | Tokens, `Appearance.qml`, `Material.qml`, shader du grain, empaquetage de la police |
| 2 | Capsule (apps et plugin), menu de disposition, ligne d'horizon de la fenêtre active, repli sans Genie | `WindowControls.qml`, `Titlebar.cpp`, `GenieDraw.cpp`, `Minimize.cpp` |
| 3 | Dock :<br>• formes Ligne d'horizon et Étagère en Brume, réglage en direct ;<br>• traits indicateurs ;<br>• attention sans saut ;<br>• pas de grossissement, de rebond, de poof ni d'éventail ;<br>• dossiers en panneau.<br>Premier D1b à la fin du lot | `shell/dock/`, `docs/specs/dock.md`, `apps/settings/`, rapport D1b |
| 4 | Brume sur toutes les surfaces, ombres, menus, barres latérales et barres d'outils, couleurs végétales, alias fontconfig retirés, symboles sur la grille Grassfield (`icon_strokes.py` recalculé), retrait de `glass.*` | `looknfeel.lua`, `windows.lua`, composants `Grassfield.Ui`, `fonts.conf`, `branding/icons/` |
| 5 | Bureaux nommables et Vue d'ensemble ; Plateaux ; Recherche et panneau Apps | `shell/overview/`, `shell/stages/`, `shell/search/`, `shell/apps/` |
| 6 | Pousse et repli selon la spec de mouvement, sons, Réglages rapides, Le Fil, lexique dans les fichiers de traduction, Quoi de neuf, écran de verrouillage (revue de sécurité) | `shell/overlay/`, `shell/notifications/`, `shell/security/lock/`, `translations/` |
| 7 | D1a, D1b et D1c ; revue juridique ; rc10, puis 1.0 après le lot 13 (Q-73, Q-79 et Q-82) | `docs/testing/`, notes de version |
| 8 | Dispositions (R-6.14.2 à R-6.14.5), en quatre pull requests :<br>• catalogue modifiable dans le plugin ;<br>• éditeur et disposition active ;<br>• Maj pendant le glisser et bandeau ;<br>• retour des fenêtres au rebranchement | `compositor/`, `shell/overlay/`, `apps/settings/`, `docs/specs/tiling.md` |
| 9 | Outils du quotidien (R-6.14.6 à R-6.14.8), une pull request par surface (revue R12 pour Rester éveillé) | `apps/files/`, `shell/capture/`, `shell/search/`, `shell/overlay/`, `apps/settings/` |
| 10 | Fenêtres (R-6.14.9) : garder au premier plan (prototype d'abord), miniature vivante, Mise en place | `compositor/`, `shell/` |
| 11 | Présentation (R-6.14.10) | `compositor/`, `shell/capture/`, `apps/screenshot/` |
| 12 | Clavier (R-6.14.11, R-6.14.12 ; revue R12) | `apps/settings/`, `config/hypr/`, `shell/` |
| 13 | Demander, Dire et Agir (§ 6.15, ADR-0094), une pull request par tranche (26) :<br>• 1. Demander avec Ollama ;<br>• 2. Dire, voir, annuler ;<br>• 3. Pourquoi ;<br>• 4. un texte ou une zone de l'écran ;<br>• 5. garder et retrouver ;<br>• 6. les menus des apps ;<br>• 7. les agents, avec accord ;<br>• 8. Demander avec Claude Code puis Codex, sans attendre l'avis juridique (Q-140).<br>Revue de sécurité (R12) pour les tranches marquées dans l'ADR. Une tranche qui rate son seuil ou sa revue est retirée, la 1.0 n'attend pas (Q-82) | `shell/search/`, `shell/platform/`, `packaging/bin/`, `apps/settings/`, `docs/specs/security.md` |
| 14 | José (§ 6.15, Q-178 à Q-187, ADR-0123), une pull request par étape de `docs/release/jose-plan.md` : le socle, le panneau, le texte sélectionné et la voix, les apps, les actions, les déclencheurs, la réponse à voix haute, les affaires de la personne. Un ADR et la revue R12 avant le code de chaque étape qui envoie ou lit quelque chose de nouveau. Une étape qui rate est laissée de côté (Q-82), sauf les trois de Q-187 | `shell/`, `apps/`, `packaging/bin/`, `docs/specs/` |
| 15 | L'image Grassfield OS (Q-201, Q-202, ADR-0133), d'après `docs/release/image-plan.md` : la liste des apps, le dépôt de l'image, la session unique, les mots, l'installateur, l'assistant de premier démarrage (§ 6.10), les licences, la distribution, les essais en machine virtuelle puis sur de vrais ordinateurs. Revue R12 pour l'installateur, la connexion, la signature et les mises à jour. L'indépendance vis-à-vis d'Omarchy n'en fait pas partie | `grassfieldhq/grassfield-iso`, `packaging/`, `apps/store/`, `apps/settings/`, `translations/` |

D1b n'attend pas les lots 8 à 15 : ses captures (bureau, fenêtre d'app, Vue d'ensemble) ne montrent aucune de ces surfaces. Il est repassé seulement si l'un de ces lots en change une. La revue juridique D1c reçoit un complément pour le bandeau, les zones et l'éditeur.

**Après les lots : la preuve.** Les lots 0 à 13 sont dans `main` depuis la rc16 ; le lot 14, José, a son plan (Q-180), et le lot 15, l'image, aussi (Q-201). Hors de ces deux lots, aucune fonctionnalité nouvelle jusqu'à la 1.0 (Q-163) : on corrige, on mesure, on teste, on documente ou on retire. L'ordre du travail et ce qui prouve chaque étape sont dans `docs/release/1.0-plan.md`.

---

## 13. Décisions du propriétaire

| N° | Date | Question | Décision |
|---|---|---|---|
| Q-1 | 30 nov. | Silhouette du Dock | Flottant et centré en bas, avec une forme originale (R-4.2.6). |
| Q-2 | 30 nov. | Police de titres | **Fraunces** (R-5.3.2). *Remplacée par Q-176.* |
| Q-3 | 30 nov. | Côté des contrôles | **À gauche par défaut**, la droite en réglage (R-4.1.5). |
| Q-4 | 30 nov. | Nom de Stages | **Plateaux / Plateaus** (R-4.8.2). |
| Q-5 | 30 nov. | Seuils de D1 | **Validés** (§ 11). |
| Q-6 | 30 nov. | Forme du Dock | **Ligne d'horizon** (par défaut) **ou Étagère en Brume**, au choix (R-4.2.6). |
| Q-7 | 30 nov. | Forme des contrôles | **Capsule** (R-4.1.3). |
| Q-8 | 1er déc. | Matériau | **Au choix** : Opaque, Brume (par défaut), Brume légère (§ 5.2). |
| Q-9 | 1er déc. | Typographie | **Validée** : Inter pour le texte, Fraunces pour les titres (§ 5.3). *Remplacée par Q-176.* |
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
| Q-60 | 25 déc. | Terminal | **Une app Terminal Grassfield, à la place de foot** (ADR-0102) : une app native (Qt Quick, `Grassfield.Ui`) sur le moteur de Ghostty, `libghostty-vt`, utilisé tel qu'Arch le livre. Elle est tout de suite le terminal par défaut de la session Grassfield (Super+Entrée, Dock, Fichiers, lanceurs d'Omarchy). foot n'est ni retiré ni modifié (§ 10) et reste un choix dans Réglages › Apps par défaut ; un terminal que la personne a choisi reste le sien. Le fond est opaque (la Brume reste la seule matière translucide, R-5.2.1), les 16 couleurs sont tirées de la palette, un jeu par mode, et la police est la police à chasse fixe du système. La ligne d'horizon au pied d'un onglet dit la progression d'une commande (Q-53). Les raccourcis des onglets et des volets prennent Ctrl+Maj, parce que Ctrl seul appartient aux programmes ; Super y est la touche de commande, comme dans les autres apps (Q-83) : Super+T, N, D, F. Le Terminal entre dans le périmètre de la 1.0 (Q-24) et passe les mêmes portes avant la version publique. |
| Q-61 | 24 déc. | Ctrl+←/→ et Ctrl+1 à 9 | **Rendus aux apps** : les bureaux passent sur Super+Alt+←/→ et Super+Ctrl+1 à 9, avec Maj la fenêtre suit ; un réglage du Clavier rend Ctrl aux bureaux (ADR-0098, qui modifie l'ADR-0002). |
| Q-62 | 24 déc. | Réduire la transparence | **100 % opaque** : plus aucun texte ne passe à travers un panneau. |
| Q-63 | 24 déc. | Ouverture d'un fichier texte | **Un éditeur graphique par défaut** ; Neovim reste dans « Ouvrir avec », et le choix de la personne gagne toujours. |
| Q-64 | 24 déc. | Portable sur batterie | **Veille après 15 minutes d'inactivité** ; jamais sur secteur. |
| Q-65 | 24 déc. | Sanaga et Notes dans le Dock | **Épinglés seulement une fois au style de Grassfield** ; d'ici là, installés mais pas dans le Dock par défaut. Fait le 25 décembre dans leurs dépôts (capsule, police, icônes, menus dans la barre) : ils restent épinglés, et la rc15 ne se publie qu'avec ces versions. |
| Q-66 | 25 déc. | Fichiers et Regard : la cible (audit du 25 déc., question 1) | **Une section du cahier** (§ 6.13), avec ses règles R-6.13.1 à R-6.13.14, à la place du but de parité de `docs/specs/files.md`, aboli par l'ADR-0068. |
| Q-67 | 25 déc. | La place de Folio, le gestionnaire de fichiers d'Omarchy (question 2) | **Dans une session Grassfield, Fichiers répond seul**, y compris à « Afficher dans le dossier ». Folio reste installé et garde la session Omarchy (R-6.13.2). |
| Q-68 | 25 déc. | L'index de recherche (question 3) | **`localsearch` reste facultatif** : l'index accélère, le parcours du disque complète (R-6.13.4). |
| Q-69 | 25 déc. | L'aperçu des documents bureautiques (question 4) | **Oui, avec LibreOffice**, dans un processus isolé, sans réseau, borné en temps et en mémoire, après revue de sécurité (R-6.13.6). |
| Q-70 | 25 déc. | Deux volets dans une fenêtre (question 5) | **Oui, à l'étape 3 du plan de l'audit**, dans une forme propre à Grassfield (R-6.13.13). |
| Q-71 | 25 déc. | Les dépendances de Fichiers (question 6) | **`udiskie`, `kimageformats` et `ffmpegthumbnailer` deviennent fermes** ; `papers` est déclaré facultatif, avec son rôle (les vignettes des PDF). |
| Q-72 | 26 déc. | Google Drive et les téléphones dans Fichiers (ligne E3.6, ADR-0090) | **Google Drive : rien pour l'instant.** Google a retiré à KDE l'accès à Drive : `kio-gdrive` ne lit plus aucun fichier. La question se rouvre si cet accès revient. **`usbmuxd` est déclaré facultatif**, avec son rôle (les téléphones qui parlent AFC). |
| Q-73 | 25 déc. | Dispositions avancées et outils intégrés : avant ou après la 1.0 | **Avant la 1.0** : les lots 8 à 12 (§ 12) s'ajoutent aux conditions de la 1.0 publique (ADR-0079, qui amende la règle de sortie de l'ADR-0068). |
| Q-74 | 25 déc. | Éditeur de zones et dispositions pendant le glisser | **Oui, rouverts et pris**. Les refus d'octobre (ADR-0036) mesuraient Grassfield à un autre système, ce que l'ADR-0068 a aboli : la barre pendant le glisser (T1b) pour garder à la barre de menus son rôle macOS, l'éditeur de zones (W30) parce qu'il n'était au cœur d'aucune des deux références (R-6.14.2 à R-6.14.4). |
| Q-75 | 25 déc. | Outils à écarter | **Cinq écartés** : éditeur de registre, éditeur du fichier hosts, éditeur de variables d'environnement, suggestions de paquets dans le terminal, clavier et souris partagés entre ordinateurs (§ 10). Le 26 déc., le lot C6 de Connect apporte ce cinquième, éteint d'origine, avec une permission par appareil (Q-132). *À confirmer par le propriétaire ; pour revenir : retirer les permissions `input` et `control`.* |
| Q-76 | 26 déc. | Verrouiller pendant l'enregistrement d'un raccourci | **Accepté** : tant que le champ de Réglages enregistre (dix secondes au plus, et seulement quand il a le clavier), Super+Ctrl+Q arrive au champ, qui répond « déjà pris par Verrouiller », et ne verrouille pas l'écran (R-6.14.11 ; `docs/specs/shortcuts.md`). |
| Q-77 | 26 déc. | Modèles d'IA distants | **Autorisés** : la décision D-net de l'ADR-0067 (« rien ne quitte la machine ») est modifiée. Conditions proposées avec la question et gardées : désactivé par défaut, choix explicite service par service, destination et texte visibles avant l'envoi (§ 6.15, ADR-0094). |
| Q-78 | 26 déc. | Un agent peut-il agir sur le système ? | **Oui**, par une liste fermée de commandes, avec l'accord demandé par Grassfield et une revue de sécurité (R12) ; la lecture seule d'abord (ADR-0094). |
| Q-79 | 26 déc. | L'IA, avant ou après la 1.0 ? | **Avant** : c'est le lot 13 (§ 12). |
| Q-80 | 26 déc. | Aller plus loin que « Demander » ? | **Oui, tout avant la 1.0** : dire et annuler, le diagnostic, un texte ou une zone de l'écran, garder et retrouver, les menus des apps (§ 6.15, lot 13 étendu à 26 tranches, ADR-0094). |
| Q-81 | 26 déc. | Un modèle peut-il proposer des actions ? | **Oui** : dans une liste fermée, vérifiées et affichées par Grassfield. Seul le Retour de la personne les lance (ADR-0094, D-1 et D-10). |
| Q-82 | 26 déc. | Une tranche du lot 13 rate son seuil ou sa revue | **Elle est retirée et la 1.0 sort sans elle** (§ 12). |
| Q-83 | 24 déc. | Super, touche de commande des apps (audit du 24 déc.) | **Oui, pour toutes les lettres** : Super+S enregistre, Super+T ouvre un onglet, Super+F cherche ; Q, W, M et H restent à la fenêtre ; Super+Ctrl est au shell (Le Fil : Super+Ctrl+H ; flottante ou en mosaïque : Super+Ctrl+G) ; Super+/ montre les raccourcis (ADR-0098). Numérotée Q-60 jusqu'au 26 décembre. |
| Q-84 | 26 déc. | Les touches suivent leur signe | Super+-, Super+, ou Super+/ : **la touche qui écrit ce signe** sur le clavier choisi, et non sa place sur un clavier américain ; un chiffre est la touche du chiffre, avec ou sans Maj. Une touche tenue se répète après 500 ms. F1 est l'aide de l'app ; la liste des raccourcis est sur Super+/ et Super+F1 (et F1 sur le bureau). *Appliquée, à confirmer ; pour revenir : `config/hypr/grassfield/keys.lua`.* |
| Q-85 | 26 déc. | La touche Super seule | Pressée et relâchée seule, elle **ouvre Apps**. Les autres habitudes de Windows (Super+L, Super+D, Super+E…) sont derrière un second interrupteur, éteint : elles prendraient les commandes des apps (Super+V colle). *Appliquée, à confirmer ; pour revenir : deux interrupteurs dans Réglages › Clavier.* |
| Q-86 | 26 déc. | Des raccourcis à soi | **Changés dans Réglages** en pressant les touches ensemble dans la case (Q-76), ou en cochant Super, Ctrl, Alt, Maj et en tapant la dernière touche ; copier, coller et les autres commandes des apps ne changent pas. Une touche déjà prise est dite avant ; l'autre action n'a alors plus de raccourci. Verrouiller, Arrêter une app et l'arrêt d'un enregistrement gardent toujours leur touche (R-6.14.11). Les touches rémanentes existent (ADR-0097). *Appliquée, à confirmer ; pour revenir : « Tout remettre », ou effacer `~/.config/grassfield/shortcuts.lua`.* |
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
| Q-108 | 26 déc. | Mises à jour et installation | Quand le serveur de Grassfield ne répond pas, **« Mettre à jour sans Grassfield »** est proposé. Le script d'installation pose une question et demande un mot de passe, au début. « Quoi de neuf » montre trois lignes, puis toutes. Instantanés du système et firmware sont dans Mises à jour (la feuille des instantanés : Q-130). *Appliquée, à confirmer ; pour revenir : `grassfield-update-run`, `grassfield-install.sh.in`.* |
| Q-109 | 26 déc. | Une recherche sans réponse | **« Rechercher dans le Store » et « Rechercher sur Internet »**, avec le navigateur et le moteur de la personne ; rien ne part avant qu'elle ne choisisse. Un nom n'est pas un ordre : « ordinateur » ne met pas en veille (ADR-0099). *Appliquée, à confirmer ; pour revenir : `Search.elsewhere`.* |
| Q-110 | 26 déc. | L'ordre d'Apps | **Ce que la personne place vient d'abord**, le reste suit par nom ; un dossier se fait en posant une app sur une autre. Le clic droit ouvre un menu. Pas de ligne « souvent utilisées » : elle bougerait toute seule. *Appliquée, à confirmer ; pour revenir : Présentation › Ranger par nom.* |
| Q-111 | 26 déc. | Émojis et caractères | Lettres accentuées, signes, monnaies et flèches s'ajoutent aux émojis ; **une seule couleur de peau** pour tous ; mots français ; Super+; l'ouvre aussi. Ce qui était copié revient après l'émoji (ADR-0034). *Appliquée, à confirmer ; pour revenir : `Characters.js`, `Emoji.lend`.* |
| Q-112 | 26 déc. | Fermer un mémo | **Fermer range le mémo, il est gardé** ; « Supprimer le mémo… » est une autre commande, et demande (ADR-0051). *Appliquée, à confirmer ; pour revenir : « Afficher tous les mémos ».* |
| Q-113 | 26 déc. | Capture et Visionneuse | L'image d'une fenêtre a sa barre et ses coins arrondis, sans ce qui la couvre. « Pivoter » dans la Visionneuse **tourne le fichier**, là où rien n'est perdu ; recadrer et réduire font toujours un nouveau fichier. « Autre dossier… » pour les captures. *Appliquée, à confirmer ; pour revenir : `capture.location` ; `ImageView.qml`.* |
| Q-114 | 26 déc. | Partager son écran dans un navigateur | **Un seul choix pour un partage**, au lieu de deux questions dont la seconde laissait l'image blanche. « Se souvenir » reste décoché, et une phrase dit que ce choix vaut tant que l'app est ouverte. Le propriétaire avait refusé un autre remède le 8 novembre : **à confirmer en premier**. *Appliquée, à confirmer ; pour revenir : `grassfield-portal`, ADR-0035.* |
| Q-115 | 26 déc. | Accessibilité | Le lecteur d'écran est **Orca**, installé depuis Réglages quand on le demande ; Super+F5. Filtres de couleur (Super+Alt+9), clavier à l'écran, zoom qui suit ce qu'on tape. Ce qui n'existe pas encore est dit. *Appliquée, à confirmer ; pour revenir : Réglages › Accessibilité (ADR-0095).* |
| Q-116 | 26 déc. | Réseau et Bluetooth | Un VPN ajouté par un fichier **arrive éteint**. Un changement d'adresse est un essai : sans réseau, l'ancien revient seul. Le pare-feu s'allume dans le terminal d'Omarchy, après une feuille qui l'explique. L'ordinateur est visible en Bluetooth tant que la page est ouverte. *Appliquée, à confirmer ; pour revenir : Réglages › Réseau, Bluetooth.* |
| Q-117 | 26 déc. | Des outils du quotidien, à leur place | **Pas de page « Outils »** : partage de connexion, polices, profil de couleur, rotation de l'écran, numérisation, chacun dans la page où on le cherche. La sauvegarde, confiée à Déjà Dup à cette date, est **remplacée par Q-129** (« On prend le meilleur de chacun », le propriétaire, 26 décembre 2026). Rouvrir les apps à l'ouverture de session et tourner l'écran sont éteints d'origine (ADR-0095). *Appliquée, à confirmer ; pour revenir : l'interrupteur de chacun.* |
| Q-118 | 26 déc. | Langues, régions, comptes | Dates et nombres suivent **la région choisie, dans toutes les apps** ; les noms suivent la langue des mots. Une langue que Grassfield ne parle pas : la liste le dit avant, et les dates suivent l'anglais. Un nouveau compte choisit sa langue ; l'écran de connexion la suit. Japonais, chinois et coréen passent par Omarchy. *Appliquée, à confirmer ; pour revenir : Réglages › Général › Langue et région ; Utilisateurs.* |
| Q-119 | 26 déc. | Fichiers | Les dossiers de la personne portent leur nom dans sa langue, **sans être renommés sur le disque**. Chercher dans le contenu des documents est **proposé, pas installé d'office** (ADR-0027). Renommer plusieurs éléments s'ouvre sur « Nom et numéro ». Une archive reçue d'une autre app s'ouvre dans Fichiers. *Appliquée, à confirmer ; pour revenir : `shownFolderName`, `documentindex.*`.* |
| Q-120 | 26 déc. | Réglages d'origine | « Rétablir » **ne touche pas** aux apps du Dock, à l'historique du presse-papiers, au lecteur d'écran, ni à ce qui appartient à l'ordinateur (réseau, écrans, clavier, comptes). Un fichier de réglages abîmé est gardé, et le dernier bon est proposé. *Appliquée, à confirmer ; pour revenir : `Restore.js`, `SettingsStore.keepLast`.* |
| Q-121 | 26 déc. | Les mots | « Mettre en veille » (jamais « suspendre »), « Étiquettes » (jamais « tags »), « app », « Arrêter », « autorisation », « construire » : la table est dans `docs/design-system.md` § 13, et un contrôle refuse les mots retirés. *Appliquée, à confirmer ; pour revenir : `tests/ci/ui_names.py`, les traductions.* |
| Q-122 | 26 déc. | Les ADR livrées sans être acceptées | Quatorze décisions livrées se disaient « proposées » : elles sont **acceptées telles que construites**, par délégation. L'ADR-0023 (une seule définition de construction) n'a jamais été faite et le dit. *Appliquée, à confirmer ; pour revenir : `docs/decisions/`.* |
| Q-123 | 26 déc. | Un document ouvert depuis un serveur | **Fichiers en garde une copie de travail** et renvoie chaque enregistrement. Si le serveur ne répond pas, rien n'est perdu : la copie reste, une notification le dit, et l'envoi reprend (ADR-0093). *Appliquée, à confirmer ; pour revenir : l'unité `grassfield-server-documents.service`.* |
| Q-124 | 26 déc. | La corbeille, les archives, Annuler | La corbeille dit quand et d'où chaque élément a été jeté. Un double-clic ouvre une archive, sauf une bande dessinée (`.cbz`) ou une image disque. Annuler « Dupliquer », « Compresser » ou « Décompresser » **met le résultat à la corbeille**, sans l'effacer. *Appliquée, à confirmer ; pour revenir : `docs/specs/files.md`.* |
| Q-125 | 26 déc. | Horloge mondiale, activité de l'ordinateur | L'horloge mondiale d'un contributeur est reprise, **éteinte d'origine** ; elle dit à quel service elle demande la météo. Le widget Système montre aussi le réseau ; pas d'élément de plus dans la barre pour qui n'en demande pas : l'activité de l'ordinateur et les limites des agents d'IA y viennent en option, **éteintes d'origine** elles aussi (reprises du même contributeur, ADR-0106). *Appliquée, à confirmer ; pour revenir : `menubar.showWorldClock`, `menubar.showSystemStats`, `menubar.showAgentUsage`.* |
| Q-126 | 26 déc. | Pavé tactile, hibernation | Éteint par sa touche, le pavé **revient seul** quand la dernière souris s'en va. « Hiberner » n'est proposé que s'il est configuré, et agit aussitôt, comme « Mettre en veille ». *Appliquée, à confirmer ; pour revenir : `Touchpad.qml`, `Power.canHibernate`.* |
| Q-127 | 26 déc. | Le partage de connexion et le pare-feu | L'accès ouvert dans le pare-feu **reste ouvert** quand on arrête le partage ; une ligne le dit et permet de le fermer. Le mot de passe du réseau partagé se lit en clair sur sa feuille : on le lit à un invité. *Appliquée, à confirmer ; pour revenir : Réglages › Wi-Fi ; `HotspotGroup.qml`.* |
| Q-128 | 26 déc. | Ce qu'on copie et l'app qu'on ferme | Ce qu'on a copié **reste après la fermeture de son app**, en mémoire seulement, jusqu'à la copie suivante ou la fin de la session, même historique éteint. Une copie marquée comme un mot de passe n'est jamais gardée. « Effacer l'historique » vide aussi cette copie. *Appliquée, à confirmer ; pour revenir : `wanted` dans `shell/services/Clipboard.qml` (ADR-0101).* |
| Q-129 | 26 déc. | Sauvegardes | **Un panneau « Sauvegardes »** dans Réglages › Général (ADR-0104, `docs/specs/backup.md`) : le dossier personnel, chaque heure, vers un ou plusieurs emplacements au choix (un dossier ou un disque interne, un disque externe, un dossier partagé par Windows ou un NAS, un serveur WebDAV comme Nextcloud, un cloud déjà réglé dans rclone, un serveur S3 ou SFTP), chiffré, par `restic`, sans démon ni droit d'administrateur. La clé est générée, gardée dans le Coffre, et une **fiche de récupération** est obligatoire avant la première sauvegarde automatique. Conservation : 24 heures, 7 jours, 5 semaines, 12 mois, ou tout tant qu'il reste de la place, au choix. Restauration complète depuis Réglages, avec ou sans connexion selon l'emplacement ; « Versions précédentes… » dans Fichiers. Une restauration ne remplace jamais un fichier sans en garder la version actuelle. Le travail commence maintenant, sans attendre la 1.0. Face à Déjà Dup (Q-117), le propriétaire a répondu le 26 décembre 2026 : **« On prend le meilleur de chacun. »** Une seule interface, celle de Grassfield ; ce que Déjà Dup fait mieux s'y ajoute : d'autres emplacements, tout garder si on le veut, des sauvegardes qu'une autre app sait ouvrir. Un Déjà Dup installé n'est pas touché. |
| Q-130 | 26 déc. | Instantanés du système | **Voir, créer et démarrer** un instantané du système depuis Réglages (ADR-0105, revue R12) ; la restauration reste celle d'Omarchy. Les instantanés protègent le système, sur le même disque ; ils ne remplacent pas une sauvegarde, et l'interface le dit. Une seule feuille, « Instantanés du système… », ouverte depuis Mises à jour (Q-108) et depuis Sauvegardes. |
| Q-131 | 26 déc. | Connect : le moteur (ADR-0103) | **KDE Connect et PipeWire sous l'interface de Grassfield** : Grassfield dessine tout et décide des permissions ; il n'écrit pas son propre protocole réseau. |
| Q-132 | 26 déc. | Connect : le calendrier | **Après la 1.0 publique** : construit sur ses propres branches, lot par lot, chacun avec sa revue de sécurité (R12). Le même jour, à la demande du propriétaire, Connect est **entré dans `main`, éteint d'origine** (R-6.16.3). *À confirmer ; pour revenir : retirer la page Connect et ses unités, rien d'autre n'en dépend.* |
| Q-133 | 26 déc. | Connect : l'activation | **Désactivé par défaut**, installé seulement quand la personne l'active. |
| Q-134 | 26 déc. | Connect : le premier téléphone | **Android d'abord** ; les notifications de l'iPhone sans application viennent au lot C5. |
| Q-135 | 26 déc. | Connect : le nom de l'app des messages | **Messages** : le mot ordinaire est gardé. La revue juridique D1c le voit quand même. |
| Q-136 | 26 déc. | Le nom des produits des autres | **On écrit leur vrai nom** : « iPhone », « Android », « WhatsApp »… quand l'interface parle d'eux (R-4.8.6). |
| Q-137 | 26 déc. | Connect : répondre depuis un iPhone | **Oui** : ses SMS et ses iMessages reçoivent leur réponse ici, dans la bulle et dans Messages (lot C7). WhatsApp aussi « si possible » : il ne l'est pas dans la bulle, puisque l'iPhone ne donne aucun moyen d'envoyer du texte à une app ; un bouton ouvre la conversation dans WhatsApp Web, la voie officielle. |
| Q-138 | 26 déc. | Connect : les boutons de la capsule | **Gardés** : Refuser et Répondre pendant qu'un téléphone sonne, seule exception à Q-51. |
| Q-139 | 26 déc. | Connect : ajouter un téléphone | **Un guide illustré avec un code QR**, qui mène à KDE Connect dans la boutique choisie (Google Play, F-Droid, App Store). Une app Grassfield pour téléphone n'est pas décidée ; elle se rediscute après l'essai sur de vrais téléphones. |
| Q-140 | 26 déc. | Demander à Claude et à Codex (tranches 8.1 et 8.2) : attendre l'avis juridique pour les fusionner ? | **Non** : la question posée à la revue juridique (D1c) ne retient pas leur fusion. Elle reste ouverte et sans réponse ; les deux services restent désactivés par défaut ; si la réponse est non, une modification les retire. La revue de sécurité (R12) et Q-82 valent toujours (§ 6.15, ADR-0094 D-8). |
| Q-141 | 26 déc. | Le symbole de Grassfield | **« Horizon »** : deux collines aux profils en cloche, une proche et une lointaine, plus haute, séparées par un filet de brume et posées au-dessus d'une ligne d'horizon. Il **remplace « Deux reliefs »** (31 octobre 2026) partout où le symbole est montré ; « Deux reliefs » reste le principe de profondeur (§ 5.2). Il entre dans cette version, en même temps que sur le site. La ligne appartient au symbole : aucune fenêtre n'en porte (Q-44). La revue juridique D1c, avec la recherche d'antériorité de ce dessin, **reste à faire** (ADR-0040). |
| Q-142 | 27 déc. | L'écran de démarrage, avec Omarchy 4.6 | **Celui d'Omarchy est laissé.** Depuis la 4.6.0, la plus ancienne que Grassfield accepte, Omarchy le dessine lui-même : sur presque tous les ordinateurs, le thème de Grassfield (ADR-0042) ne s'y voit plus, seulement à l'extinction et au redémarrage. Le script d'installation n'y touche plus. Appliquée, à confirmer. L'autre choix : donner l'apparence de Grassfield à l'outil d'Omarchy, à étudier après la 1.0. |
| Q-143 | 27 déc. | Le Store par ses catégories | Découvrir s'ouvre sur **neuf cartes de couleur**, une par catégorie, sur les couleurs de la palette et quatre couleurs nouvelles de la même terre (Myrtille, Bruyère, Loch, Tourbe). La page Catégories disparaît : les catégories sont **dans la barre latérale**. *Appliquée, à confirmer ; pour revenir : ADR-0107, `CategoryMosaic.qml`, `Main.qml` (`sidebarItems`).* |
| Q-144 | 27 déc. | Les raccourcis du Store | Ctrl+1, 2 et 3 ouvrent **Découvrir, Mises à jour et Installées**. Les catégories n'ont pas de raccourci. *Appliquée, à confirmer ; pour revenir : `Main.qml` (`keyItems`).* |
| Q-145 | 27 déc. | La fiche d'une app | Un bandeau clair à la couleur de sa catégorie, un seul bouton plein, puis **quatre cartes** : source, version, téléchargement, licence. « Informations » ne les répète plus. *Appliquée, à confirmer ; pour revenir : `ProductPage.qml`.* |
| Q-146 | 27 déc. | La fin d'une installation | Fenêtre ouverte, **une ligne le dit quelques secondes** au bas du Store. Fenêtre fermée, la notification le dit comme avant. *Appliquée, à confirmer ; pour revenir : `Main.qml` (`said`).* |
| Q-147 | 27 déc. | Les apps montrées sur les cartes | Celles du catalogue d'abord, puis **une courte liste d'apps libres connues**, écrite dans le code. Le Store ne mesure aucune popularité. « Mises à jour récemment » suit les dates que publient les apps. *Appliquée, à confirmer ; pour revenir : `apps/store/src/discover.cpp`.* |
| Q-148 | 27 déc. | Une commande pour les logiciels | **`grassland`**, qui fonctionne comme `dnf` : elle montre les versions des différentes sources avec leurs détails, et la personne choisit. pacman n'est plus tapé (ADR-0108). |
| Q-149 | 27 déc. | Ce que `grassland` installe | **Tous les paquets**, pas seulement les apps. Par un programme root séparé, lancé par `sudo`, qui garde les protections du Store (revue R12). *Confirmé par le propriétaire le 27 décembre.* |
| Q-150 | 27 déc. | Au-delà de `dnf` | **Tous les ajouts proposés** : diagnostic, exporter et importer, « pourquoi ce paquet », changer de source, aide pour une commande absente, traduction d'office, apps web, autorisations, redémarrage nécessaire, canal, failles connues, sortie JSON. |
| Q-151 | 27 déc. | Sources et sortie de `grassland` | Arch recommandé ; Flathub éteint et proposé une fois ; AUR éteint et jamais recommandé ; sortie avec la **1.0** (le plan disait d'abord 1.1). *Confirmé par le propriétaire le 27 décembre.* |
| Q-152 | 27 déc. | À qui est Grassfield, et à quel prix | À **Chapdel KAMGA, à titre personnel**. Gratuit, sans offre payante. L'éditeur est nommé sur le site, sans adresse postale ; contact@ et security@grassfield.site (ADR-0109). |
| Q-153 | 27 déc. | Confidentialité | Une **politique de confidentialité** en français et en anglais, dans Réglages et sur le site. Un réglage pour les **pochettes d'album depuis Internet**. Le texte des notifications du téléphone **n'est plus écrit sur le disque** (`docs/specs/privacy.md`). |
| Q-154 | 27 déc. | Le thème d'icônes | **MacTahoe et Pebble sont gardés tels quels**, sosies compris. Exception écrite à la règle « aucune icône d'Apple, tracée ou copiée », qui vaut pour tout ce que le projet dessine. Confirme Q-20. |
| Q-155 | 27 déc. | La revue juridique (D1c) | **Fermée sans avocat.** Une analyse préparatoire a été faite avec un assistant d'IA ; le propriétaire accepte les questions restantes (ADR-0109). |
| Q-156 | 27 déc. | Le nom et le logo | « Grassfield », « Sanaga », « grassland » et « Horizon » sont **gardés sans recherche d'antériorité** ni dépôt. Le logo reste la marque du propriétaire ; chacun peut le **redistribuer non modifié** avec Grassfield (`TRADEMARKS.md`). |
| Q-157 | 27 déc. | Les services des autres | **Claude et Codex restent** dans « Demander », éteints d'origine (Q-140) ; une lettre est écrite à chaque société. « Usage des agents » et les images de la NASA restent tels quels. |
| Q-158 | 27 déc. | Le service de mots de passe pour KIO | **Gardé tel quel** ; `THIRD_PARTY.md` dit d'après quoi il a été écrit. |
| Q-159 | 27 déc. | Les textes publics | Grassfield ne se présente **plus comme une copie de macOS**. La part de l'IA et l'absence d'affiliation avec les marques citées sont dites. Les données personnelles du propriétaire quittent les fichiers actuels ; l'historique n'est pas réécrit. |
| Q-160 | 27 déc. | Contributions et règlements | La règle actuelle de contribution est gardée, sans signature. **Aucune note de position** sur les lois sur l'âge, le CRA, l'IA ou les brevets. Les anciennes captures du site restent jusqu'aux nouvelles. |
| Q-161 | 28 déc. | Ce qu'est la 1.0 | **Grassfield Desktop sur Omarchy**, lots 0 à 13 (§ 12). L'ISO, l'installateur, le SDK et les extensions viennent après. *Remplacée par Q-201, sauf pour le SDK et les extensions.* |
| Q-162 | 28 déc. | Sortir d'Omarchy | **Une étude de coût d'abord**, dans un ADR que le propriétaire accepte ou refuse. Aucun code avant sa réponse ; d'ici là, § 10 ne change pas. |
| Q-163 | 28 déc. | Les nouveautés | **Aucune fonctionnalité nouvelle avant la 1.0.** Corriger, mesurer, tester, documenter et retirer restent permis ; une idée est notée pour après (`docs/release/1.0-plan.md`). |
| Q-164 | 28 déc. | La fluidité sur batterie | **Le système est aussi fluide sur batterie que sur secteur**, le mode économie d'énergie compris : c'est un choix de la personne, il ne doit rien bloquer. Rien de Grassfield n'attend une limite de processeur, ne démarre un programme au moment du clic, ni ne redessine quand rien ne bouge (ADR-0006, modification du 28 décembre). |
| Q-165 | 28 déc. | Changer d'utilisateur depuis sa session | **« Changer d'utilisateur… » dans le menu Grassfield**, avec plusieurs comptes. La session se verrouille d'abord, puis l'écran de connexion s'ouvre. Demande du propriétaire, première exception à Q-163 (ADR-0096, modification du 28 décembre). |
| Q-166 | 29 déc. | Les seuils de vitesse | **Démarrage (P5) : 4 s sur secteur, 6 s sur batterie en économie d'énergie. Un clic : 95 % des ouvertures d'Apps et de la recherche en 300 ms, sur les deux. Sur batterie, P3 garde les seuils du secteur et P1 passe à 1 point.** Une candidate dont la médiane dépasse d'un cinquième celle de la précédente se corrige avant la suite (ADR-0006, modification du 29 décembre). |
| Q-167 | 29 déc. | Continuer une page sur le téléphone | **« Continuer sur “Pixel 9” » pour la page de n'importe quel navigateur**, vers le navigateur par défaut du téléphone, et dans la 1.0. Demande du propriétaire, seconde exception à Q-163. Sans extension : le navigateur donne l'adresse par ses propres touches, à la demande seulement ; la page que le navigateur dit privée ne part pas (R-6.16.9, ADR-0110). |
| Q-168 | 29 déc. | Appeler depuis l'ordinateur | **Un appel se lance depuis l'ordinateur**, avec le téléphone relié : dans la recherche, par un nom ou un numéro, et dans Messages. Demande du propriétaire, troisième exception à Q-163. Les appels du téléphone lui-même ; ceux de WhatsApp ou de Telegram se prennent ici, et se lancent dans leur app (R-6.16.10, ADR-0111). |
| Q-169 | 29 déc. | La barre de menus en apparence sombre | **La bande est sombre sur tout fond d'écran** quand l'apparence est sombre ; en apparence claire, son ton suit toujours le fond d'écran sous la barre. Un diaporama ne fait plus passer la barre du sombre au clair. La barre reste transparente par défaut (Q-19), et la bande apparaît dans les mêmes cas (§ 6.1, n° 285). |
| Q-170 | 30 déc. | Le capot fermé | **Un réglage dans Réglages › Batterie** : « Mettre en veille » ou « Rester allumé », sur batterie et sur secteur. Demande du propriétaire, quatrième exception à Q-163. Le verrouillage n'est pas un choix : un capot fermé verrouille toujours (R-6.14.13, ADR-0010, modification du 30 décembre). |
| Q-171 | 30 déc. | Composer un numéro | **Une app Téléphone**, avec un clavier, à côté de la recherche et de Messages (Q-168). Demande du propriétaire, cinquième exception à Q-163. Elle n'apparaît que si Connect est activé (R-6.16.11, ADR-0112). |
| Q-172 | 30 déc. | Neuf idées de plus | Notées le matin pour après la 1.0, puis décidées le jour même : **Q-174**. |
| Q-173 | 30 déc. | La vitesse de charge | **En watts, dans le menu de la batterie et dans Réglages › Batterie**, pendant la charge seulement. Demande du propriétaire, sixième exception à Q-163 (R-6.14.14). |
| Q-174 | 30 déc. | Les neuf idées, et quand | **Toutes, dans une seule candidate**, avec le capot (Q-170), l'app Téléphone (Q-171) et la vitesse de charge (Q-173) : profils ; fenêtres par groupes de travail ; widgets avec lesquels on agit ; clavier et souris partagés ; mots de passe ; fichiers entre appareils ; écran externe sans fil ; téléphone comme caméra et scanner ; point du jour. Décision du propriétaire, septième exception à Q-163. La rc21 n'est pas étiquetée avant qu'ils y soient. Une partie que le matériel ou un tiers empêche est dite dans les notes, jamais annoncée comme faite (`docs/release/1.0-plan.md`, § 5). |
| Q-175 | 30 déc. | Les codes à usage unique | **Dans l'app Mots de passe, dans la rc22** : elle donne aussi les codes à six chiffres que les sites demandent après le mot de passe. Demande du propriétaire, huitième exception à Q-163. Les règles s'ajoutent au § 6.20 avec le code. |
| Q-176 | 30 déc. | Une police à Grassfield | **Grassfield Sans, pour tout le système**, à la place d'Inter pour le texte et de Fraunces pour les titres ; Grassfield Mono est installée avec elle (R-4.6.1, § 5.3, ADR-0121). Demande du propriétaire pour la prochaine version candidate, neuvième exception à Q-163. Remplace Q-2 et Q-9, et le nom en Fraunces du kit de marque (Q-106). Licence OFL 1.1, confirmée par le propriétaire le 31 décembre. |
| Q-177 | 30 déc. | Des symboles à Grassfield | **Grassfield Glyphs, dans toute l'interface**, à la place des anciens symboles (R-4.9.2, ADR-0122). Demande du propriétaire pour la même version, dixième exception à Q-163. Les noms ne changent pas ; les icônes d'app et la capsule non plus. Licence CC-BY-SA-4.0, celle des autres dessins de Grassfield, confirmée avec la précédente. |
| Q-178 | 30 déc. | L'IA à tous les niveaux du système, avec les abonnements Claude et Codex de la personne | **On la prépare sans attendre la réponse d'Anthropic ni celle d'OpenAI**, sous réserve : un refus **désactive** le service concerné, et rien d'autre. Il faut donc que chaque service s'éteigne d'un seul endroit, et que tout le reste marche sans lui. Prolonge Q-140 et Q-157. Après la 1.0, comme toute nouveauté (Q-163) : `docs/release/1.0-plan.md`, § 5. |
| Q-179 | 30 déc. | Le nom de l'IA du système | **« José »**, dans toutes les langues. Demande du propriétaire. Demander et Dire restent les verbes ; la forme ne change pas (§ 6.15) : un nom, sans visage ni personnage. Le modèle qui répond et la destination restent écrits. Sans recherche d'antériorité, comme les autres noms (Q-156). |
| Q-180 | 30 déc. | José : avant ou après la 1.0 ? | **Tout avant la 1.0** : son panneau et ses fonctions, `docs/release/jose-plan.md`. C'est le lot 14 (§ 12), onzième exception à Q-163, et la plus grande. Remplace « après la 1.0 » dans Q-178. Une étape qui rate son seuil ou sa relecture de sécurité est laissée de côté et ne retient pas la 1.0, comme pour le lot 13 (Q-82). |
| Q-181 | 30 déc. | Où vit José ? | **Dans la barre de menus** : son nom, et son panneau dessous. Idée du propriétaire, à la place d'un panneau au-dessus du Dock. Réduit, il ne reste que son nom et la ligne d'horizon (`docs/release/jose-plan.md`, § 2). |
| Q-182 | 30 déc. | Quelle touche ouvre José ? | **Super+Maj+Espace**, à côté de celle de la Recherche. Un appui ouvre le panneau, la maintenir ouvre le micro (ADR-0123 D-5). |
| Q-183 | 30 déc. | Un texte ou un document peut-il partir à Claude ou à Codex ? | **Oui**, si le service est activé et après avoir été montré en entier (ADR-0123 D-2). |
| Q-184 | 30 déc. | Et les messages, les notifications, les mémos ? | **Non** : un modèle de l'ordinateur seulement, et seulement par Ollama lui-même (ADR-0123 D-2, D-11). |
| Q-185 | 30 déc. | Demander au modèle de l'ordinateur de répondre brièvement ? | **Oui** (IA-07) : il reçoit le texte tapé et une consigne fixe (ADR-0123 D-12). |
| Q-186 | 30 déc. | Une clé d'API dans Grassfield ? | **Non**, tant qu'Anthropic n'a pas répondu (ADR-0123 D-2). |
| Q-187 | 31 déc. | Allumer ce que José fait sans avoir atteint 95 sur 100 ? | **Oui**, les trois parties : Dire avec Claude ou Codex (jamais mesuré), les actions dans les apps Grassfield (95 et 96 sur 100, puis 32 sur 40), une commande des menus de l'app active (67 sur 100). Demande du propriétaire, exception à Q-82 pour le seuil seulement : la revue R12 reste due avant la fusion. Rien ne se lance sans que la personne ait lu la liste (Q-81), et les menus ne vont jamais à un service. |
| Q-188 | 31 déc. | Quitter une app qui a plusieurs fenêtres | **Une question d'abord**, et dans la 1.0 : proposée et écrite par euxarist (demande de fusion n° 294), acceptée par le propriétaire si tout est vérifié. Exception à Q-163 (R-7.8, ADR-0098, modification du 30 décembre). Une app qui prévient déjà peut demander une seconde fois : Grassfield ne peut pas le savoir. |
| Q-189 | 31 déc. | Les fenêtres agrandies quand le Dock change de place | **Elles suivent** : le Dock qui cesse de se masquer, change de côté ou de taille, et la barre des menus de même, réajustent les fenêtres agrandies ou rangées, dans les deux sens. Défaut signalé par le propriétaire sur la rc22 (`docs/specs/tiling.md` TL42, ADR-0036 D79). Seul un réglage que la personne change compte : le Dock qui passe d'un écran à l'autre avec le pointeur ne déplace rien. |
| Q-190 | 31 déc. | L'effet de goutte, les groupes de fenêtres et une île en haut de l'écran | **Un seul plan** : la goutte est pour les apps du Dock, à l'ouverture et à la fermeture, et pour la capsule « En cours », qui s'élargit au lieu d'une île ; les menus et le reste gardent leur mouvement (`docs/release/goutte-plan.md`). Demande du propriétaire. Le moment : Q-191. |
| Q-191 | 31 déc. | Quand sort ce chantier | **Avec la rc24**, donc avant la 1.0, seul dans sa version : la rc23 ne porte que des corrections. Demande du propriétaire, exception à Q-163. Change R-4.3.1 et R-7.2, et précise Q-54 : une fenêtre lancée depuis le Dock en sort en goutte. Une étape qui rate son seuil reste dehors et ne retient pas la version, comme pour le lot 13 (Q-82) (ADR-0126, `docs/release/goutte-plan.md`). |
| Q-192 | 31 déc. | Ce qu'il y a derrière José, et si elle bouge | **Deux fonds, selon le cas**, choisis parmi quatre : du ndop là où elle est petite (son panneau), rien là où elle est grande (sa page dans Réglages, sa page dans l'Aide). Les collines de la première version sont retirées. **Elle bouge**, quand il se passe quelque chose et jamais au repos ; un mot dit toujours la même chose que son geste (ADR-0128). |
| Q-193 | 31 déc. | Le modèle et ses réglages dans la conversation | **Non** : José se fond dans le système. Le choix de qui répond, le modèle et sa configuration sont dans Réglages › José, et nulle part ailleurs ; ni la conversation, ni la Recherche, ni une réponse ne nomme le modèle. Demande du propriétaire. « Par Internet » reste écrit quand une question quitte l'ordinateur : ce mot-là est proposé avec la décision. Le choix vaut jusqu'à ce qu'on le change, et non plus pour la session ; il part de « Cet ordinateur » pour tout le monde, même pour qui avait activé un service. Modifie Q-77 et Q-179 (ADR-0123 D-13). **Touche à qui reçoit une question : la revue R12 est due.** |
| Q-194 | 1er janv. | José à l'œuvre : tout ce que montre la maquette de ses vingt scènes | **Oui, tout, et avant la 1.0.** Elle fait ou répond d'elle-même ce qu'une règle sait faire, sans modèle ; une seule forme de réponse, dans un panneau refait ; la journée en paysage, ce qui a été manqué, la météo quand on la demande ; retenir ce qu'on lui dit de retenir ; montrer où est un réglage ; venir au texte sélectionné et corriger mot par mot ; venir près du Dock quand on tient sa touche ; recevoir ce qu'on dépose ; préparer un message que la personne envoie ; six couleurs de foulard. Exception à Q-163, dans le lot 14. **Ce qu'une règle comprend est fait aussitôt et s'annule d'un bouton ; ce qu'un modèle comprend est toujours montré avant** (Q-81 ne change pas). Restent au propriétaire : un mot de bienvenue dans une autre langue, et un son à elle (ADR-0127). |
| Q-195 | 31 déc. | Un visage pour José | **Oui, et partout dans le système** : une femme africaine avec un foulard sur la tête, en hommage à une mère qui portait ce nom. Un portrait en couleurs et un symbole en silhouette ; le symbole à la place du mot dans la barre de menus ; « elle » dans tous les textes ; une page José dans Réglages ; une dédicace dans cette page et dans À propos. Modifie Q-179 (elle n'avait pas de visage) ; Q-181 reste : la barre de menus, pas le Dock. Rien de nouveau n'est lu, gardé ni envoyé. Exception à Q-163, avant la 1.0 (ADR-0128). |
| Q-196 | 2 janv. | L'apparence des apps qui ne sont pas de Grassfield | **Toutes comme celles de Grassfield, autant que leur boîte à outils le permet**, et avant la 1.0 : GTK 3, GTK 4 et libadwaita en entier, contraste renforcé compris ; un style pour les apps Qt et KDE (ADR-0129) ; les apps Flatpak faites avec GTK, sans autorisation de plus (ADR-0130 ; GTK 4 à partir de la version 4.20), celles de Qt et de KDE gardant leur style. Une app qui dessine elle-même ses contrôles (Electron, un site, un jeu) garde les siens : elle reçoit l'apparence, parfois l'accent, et le cadre de sa fenêtre. Demande du propriétaire, exception à Q-163. |
| Q-197 | 2 janv. | Des collines réalistes à la place du dessin | **Oui, par défaut partout, dès la rc26** : le bureau, le verrouillage, l'écran de connexion et les économiseurs montrent des images calculées par le projet, sur les quatre lignes de collines du dessin, aux quatre heures et dans les deux apparences. Le dessin reste quand une image ne peut pas être lue. Rien ne bouge sur le bureau ; « Nuages en mouvement » reste au choix, sur le verrouillage. Exception à Q-163. Décidé en sachant que la fluidité, la mémoire et la batterie ne sont pas mesurées sur une vraie machine ; la porte D1b les juge aussi, car des collines vertes sont un fond d'écran que d'autres systèmes ont eu. Les trois autres œuvres attendent l'après-1.0 (ADR-0131). |
| Q-198 | 2 janv. | L'audit visuel de janvier (#323) dans la rc26 | **Non** : la rc26 part de `main` ; l'audit va dans la rc27. |
| Q-201 | 2 janv. | Ce qu'est la 1.0 (remplace Q-161) | **Une image à installer, Grassfield OS, construite sur Omarchy.** Pas d'indépendance : Omarchy reste dessous, entier et non modifié, et Q-162 vaut toujours pour la suite. L'image ne propose pas la session Omarchy. C'est le lot 15, une exception à Q-163 ; les preuves de la 1.0 se font sur l'image. Confirmé le même jour : la session Omarchy reste cachée, comme secours si Grassfield ne démarre plus ; Grassfield sur un Omarchy existant reste possible pour les testeurs seulement ; la porte de l'image demande trois ordinateurs (Intel, AMD, NVIDIA), dont un avec Windows, et trois personnes qui n'ont jamais installé Linux (ADR-0133, `docs/release/image-plan.md` § 5). |
| Q-202 | 2 janv. | Les apps de l'image | **Pas de doublon** : ce que Grassfield fait déjà part (Folio, foot, Omasnap, Omaview), et ce qui ne sert qu'à quelques personnes aussi. **LibreOffice part quand la suite de Grassfield sait le remplacer, Omacalc et Plain quand Grassfield a sa calculatrice, rapide, simple et riche, et son éditeur de texte.** Les trois restent donc dans la 1.0. Confirmé le même jour : Thunderbird pour les e-mails à la place de HEY ; ni Chrome, ni Obsidian, ni Superwhisper, qui ne sont pas libres ; pas d'outil de développement que ni Grassfield ni Omarchy n'appellent. La liste : `docs/release/image-plan.md` § 3. |

Toutes les questions de direction sont tranchées.

Q-84 à Q-128 ont été prises par délégation pendant les corrections du second audit (`docs/testing/ui-audit-2026-12-25.md`). Le propriétaire les confirme ou en revient une par une ; la liste courte, la plus importante d'abord, est dans `docs/testing/decisions-2026-12-26.md`. Les numéros Q-73 à Q-82 et Q-129 à Q-140 viennent des demandes de fusion entrées dans la même version. Q-141 est une décision du propriétaire ; Q-142, prise en installant la rc16 sur un ordinateur neuf, est à confirmer comme Q-84 à Q-128. Q-143 à Q-147 ont été prises de même, le 27 décembre, pour la refonte du Store que le propriétaire a demandée. Q-152 à Q-160 sont des décisions du propriétaire, prises une par une le 27 décembre ; les numéros Q-148 à Q-151 appartiennent à la demande de fusion de `grassland` (ADR-0108). Q-161 à Q-164 sont des décisions du propriétaire, du 28 décembre.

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
| Inter « proche de SF Pro » partout | Grassfield Sans (§ 5.3) |
| Arrondis mesurés sur macOS 27 | Conservés par décision (R-4.5.1) |
| Alias fontconfig des noms Apple | Retirés (R-4.6.2) |
| Source des tokens : « mesuré sur macOS » | Source : décision Grassfield (R-5.1.2) |
| Vert `#195E3F` (interface) et `#26763F` (marque) | Palette v2 : `#27723F` et `#52AE71` (R-5.5.1) |
| Fonds de papier chaud | Fonds végétaux (R-5.5.2) |
| Vocabulaire du français d'Apple | Lexique Grassfield (R-4.8.5) |
| Symbole « Deux reliefs » (31 octobre 2026) | « Horizon » (§ 1, Q-141) |
| Stages | Plateaux / Plateaus (R-4.8.2) |
| Bureaux « Bureau N » | Bureaux nommables et persistants (§ 6.4) |

## Annexe B : glossaire

- **Brume** : le matériau translucide de Grassfield (§ 5.2).
- **Ligne d'horizon** : la forme par défaut du Dock (la ligne de la fenêtre active est retirée, Q-44).
- **Plein air** : la forme du Dock sans étagère ni ligne, les icônes seules sur le fond d'écran (Q-58).
- **Capsule** : le groupe des contrôles de fenêtre (§ 4.1).
- **Pousse** : le mouvement d'ouverture (R-7.2). **Goutte** : le mouvement entre une fenêtre et son icône du Dock (R-4.3.1). **Repli** : l'ancienne réduction, gardée en choix (§ 4.3).
- **Plateaux / Plateaus** : le mode qui groupe les fenêtres d'une tâche, anciennement Stages.
- **Sauvegardes** : les copies chiffrées du dossier personnel, et leurs versions passées (Q-129). **Fiche de récupération** : le document qui porte la clé des sauvegardes, à garder hors de l'ordinateur. **Instantané** : un état du système gardé sur le même disque par Omarchy (Q-130).
- **Demander / Ask** : poser une question à un modèle depuis la Recherche. **Dire / Say** : écrire ce qu'on veut faire, voir les actions, les lancer. **Agir / Act** : laisser un agent piloter Grassfield (§ 6.15).
- **Le Fil** : l'historique des notifications. **Calme** : ne pas déranger et les modes de concentration, un seul mode (Q-42).
- **Regard** : la fenêtre qui montre un élément sans l'ouvrir (§ 6.13). **Fiche** : la fenêtre de ses informations.
- **Horizon** : le symbole de Grassfield, deux collines au-dessus de la ligne d'horizon.
- **Deux reliefs** : le principe de profondeur à deux plans, que dessinent aussi les deux collines du symbole.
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
