# Audit visuel de janvier 2027

Demandé par le propriétaire le 1er janvier 2027, sur la rc24 (`c9f84196`). Le mandat est `ui-audit-2027-01-prompt.md`. Tout se fait sur la
branche `claude/visual-audit-2027-01`, constats et corrections ensemble.

## Méthode

Deux bancs, aucun matériel réel :

- **Banc A** : un conteneur Arch avec le vrai shell et les vraies apps sur un compositeur sans écran (sway, dessin logiciel). Il montre
  les formes, les textes, les couleurs et les alignements. Il ne montre ni le flou, ni les fenêtres de Hyprland, ni l'extension, ni la
  fluidité.
- **Banc B** : une machine virtuelle avec Omarchy, Hyprland et l'extension (`docs/testing/vm-bench.md`), sans accélération.

Vu : **S** à l'écran, **T** par un test ou un outil, **M** mesuré, **C** lu dans le code. Niveaux : **P0** travail perdu ou session
impossible ; **P1** une tâche de tous les jours échoue ou trompe ; **P2** gênant, peu clair ou incohérent ; **P3** finition.

## Résultat

24 constats : 0 P0, 0 P1, 6 P2, 18 P3.

## Couverture

| Surface | Regardé (banc A) |
|---|---|
| Composants partagés | tous, dans leurs états : clair, sombre, contraste renforcé |
| Barre des menus et ses menus, Réglages rapides, Recherche, Apps, capture, volume et luminosité, extinction, aide, jeux de fenêtres, José, horloges, bannières, Le Fil, widgets, écran de sortie | clair et sombre, français et anglais, échelles 1 et 1,25 ; une partie en contraste renforcé et à Texte 1,3 |
| Réglages | les 52 volets en clair ou en sombre ; 18 à Texte 1,3 en français, 8 en contraste renforcé |
| Fichiers, Mots de passe, Terminal, Visionneuse, Activité, Mémos, Captures, À propos | clair et sombre |
| Messages, Téléphone, Store | seulement l'état sans téléphone relié ou sans catalogue |

## Constats

### Fondations et composants

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-001 | P2 | **Cinq icônes d'app sont plus petites que les autres.** Terminal, Messages, Téléphone, Mots de passe et Connect gardent `viewBox="0 0 128 128"` : leur tuile fait 81 % du cadre, les huit autres 87,5 % (amendement du 24 décembre à l'ADR-0040). Cela se voit dans le Dock, Apps et Recherche. | `branding/icons/apps/org.grassfield.{Terminal,Messages,Phone,Passwords,Connect}.svg` | Le même `viewBox` que les autres, et un test qui le tient. | S M | À corriger |
| VQ-002 | P3 | **Le liseré de la Brume s'arrête net.** En clair, le trait blanc du haut descend le long des deux côtés puis s'arrête d'un coup à la hauteur du coin : une cassure blanc / gris-vert sur chaque panneau, carte et bannière. | `ui/Grassfield/Ui/Material.qml` (`dewRim`) | Que le trait s'efface dans le coin. | S | À corriger |
| VQ-003 | P3 | **Le champ du mot de passe a un texte indicatif plus sombre que les champs voisins.** | `ui/Grassfield/Ui/PasswordField.qml:27` | La couleur de `TextField`. Les demandes de mot de passe le dessinent : relecture R12. | S C | À corriger |
| VQ-024 | P3 | **Mots : un même réglage a deux ou trois noms français** : « Mode Avion », « Mode avion », « mode Avion » ; « Mode Économie d'énergie » et « Mode économie d'énergie » ; « US Letter » dans Imprimantes, « Lettre US » à l'impression. | `translations/grassfield_fr.ts` | Un nom par chose. | T C | À corriger |

### Shell

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-004 | P2 | **Le Fil : l'ombre des widgets est coupée au carré** à droite et en bas ; un coin sombre dépasse de la carte. Les autres cartes du Fil n'ont pas d'ombre. | `shell/widgets/WidgetHost.qml:91`, `shell/notifications/Feed.qml` | Pas d'ombre dans le Fil, comme ses autres cartes. | S | À corriger |
| VQ-005 | P2 | **Le titre du Fil est tronqué en anglais** (« The Fe… ») dès que « Undo » et la croix sont là ensemble. | `shell/notifications/FeedHead.qml` | Le mot « Calm » cède la place, pas le titre. | S | À corriger |
| VQ-006 | P3 | **Menu Réseau : deux filets l'un sous l'autre** quand la ligne d'état est masquée. | `shell/overlay/NetworkMenu.qml:44` | Un seul filet entre deux groupes, quel que soit ce qui est masqué. | S | À corriger |
| VQ-007 | P3 | **La pointe du menu du Dock n'a pas de bord** : le filet du menu passe entre elle et lui. | `shell/overlay/DockMenu.qml` | Le bord du menu suit la pointe. | S | À corriger |
| VQ-008 | P3 | **Menu Son : le titre, le haut-parleur et « Réglages du son… » ont chacun leur bord gauche.** | `shell/overlay/VolumeMenu.qml` | Le titre sur la colonne des lignes. | S C | À corriger |
| VQ-009 | P3 | **Réglages rapides, Texte à 1,3 : « Mode Avion » passe sur deux lignes** et « Désactivé » touche le bas et le bord droit de la tuile. | `shell/overlay/controlcenter/RadioRow.qml` | La taille du texte tient compte de la hauteur de la tuile. | S | À corriger |

### Apps

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-010 | P2 | **Fichiers, galerie : le panneau d'aperçu s'arrête avant ses boutons.** Ils sont sur une bande blanche, sans filet, sous un panneau vert pâle. | `apps/files/qml/PreviewPane.qml` (`actions`) | Le fond du panneau jusqu'en bas. | S | À corriger |
| VQ-011 | P3 | **« Afficher plus » pâlit avec la fenêtre** quand une autre est au premier plan, alors que le reste du contenu ne change pas : presque illisible. | `apps/files/qml/PreviewPane.qml:348` | `dimsWithWindow: false` : ce n'est pas un bouton de la barre d'outils. | S C | À corriger |
| VQ-012 | P3 | **Visionneuse : 12 px entre les groupes de sa barre d'outils et au bord**, 8 dans les autres apps. | `apps/preview/qml/Viewer.qml` | `window.itemsGap`. | M | À corriger |
| VQ-013 | P3 | **Les barres latérales n'ont pas la même marge** : 18 px dans Réglages et Fichiers, 16 dans Mots de passe et Messages, 10 dans la Store. | `apps/store/qml/Sidebar.qml`, `apps/passwords/qml/Main.qml`, `apps/messages/qml/Main.qml` | Une seule marge, un seul jeton. | M | À corriger |

### Réglages

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-014 | P2 | **Date et heure ne dit rien quand son service ne répond pas** : des lignes vides, des réglages grisés, aucune explication (`docs/specs/ui.md`, États). | `apps/settings/qml/DateTimePage.qml` | La phrase des autres volets. | S C | À corriger |
| VQ-015 | P2 | **Deux cadres ont un filet noir (blanc en sombre)** au lieu du gris des séparateurs : « Essayez sur ce dossier » (Souris, Trackpad) et la feuille de disposition des écrans. | `apps/settings/qml/ClickGroup.qml:88`, `apps/settings/qml/ArrangeSheet.qml:181` | La couleur du séparateur avec son opacité, et un contrôle qui refuse la couleur seule. | S C | À corriger |
| VQ-016 | P3 | **Curseur désactivé : ses deux étiquettes restent noires** alors que la ligne est grisée. | `apps/settings/qml/LabelledSlider.qml` | Les griser avec lui. | S | À corriger |
| VQ-017 | P3 | **Clavier, en français : « Désactivée » et « Lente » se touchent presque** (4 px). | `apps/settings/qml/LabelledSlider.qml` | Un écart lisible entre deux étiquettes voisines. | S M | À corriger |
| VQ-018 | P3 | **Un raccourci s'écrit de deux façons** : « Super + Alt + 9 » et « Super + F5 » ici, « Super+Alt+8 » partout ailleurs (R-7.6). | `AccessibilityDisplayPage.qml:91`, `AccessibilityScreenReaderPage.qml:77` | `shortcutKeys.keys()`, comme Zoom. | S C | À corriger |
| VQ-019 | P3 | **Stockage ne prend pas les symboles de Fichiers** pour Bureau, Musique et Vidéos (R-4.9.2). | `apps/settings/qml/StoragePage.qml:62` | Les mêmes. | S C | À corriger |
| VQ-020 | P3 | **Fond d'écran : l'aperçu et sa carte débordent de 4 px** de chaque côté de la colonne. | `apps/settings/qml/WallpaperPage.qml` | La marge des autres volets. | S M | À corriger |
| VQ-021 | P3 | **Souris et Trackpad : le premier bloc est 12 px plus près du titre** que dans les autres volets. | `apps/settings/qml/` (`GestureHeader`) | L'écart commun. | M | À corriger |
| VQ-022 | P3 | **VPN : une boîte grise vide** quand le service manque. | `apps/settings/qml/VpnPage.qml` | Ne pas montrer un groupe sans ligne. | S | À corriger |
| VQ-023 | P3 | **Un service absent se dit sous quatre formes** : 13 px dans la colonne, 11 px sous un groupe, centré dans une boîte, note. | Réseau, Écrans, VPN, Imprimantes, Empreinte, Wi-Fi, Bluetooth | `StateMessage` en tête de colonne, partout. | S | À corriger |

### Regardé, et laissé tel quel

- Le bouton d'un curseur désactivé reste blanc : décidé (U18, 5 novembre).
- L'écran de sortie est uni : décidé (ADR-0040, ID-10).
- Les couleurs proches de Bureau et Documents dans Stockage : palette du § 2.1, et chaque ligne dit son nom et sa taille.
- « Défaire » dans l'éditeur de disposition, « Annuler » partout ailleurs : il est à côté d'un bouton « Annuler ».

## Non vérifié

- Le flou, le mouvement, les titres de fenêtre, le bureau, le verrou et la connexion : banc B, à faire.
- La fluidité (P3), un vrai écran, plusieurs écrans, un lecteur d'écran : le portable du propriétaire.
- `tests/ci/run_mode.py` n'a pas fini en 100 s sur le banc.

## Où on en est

Parties 1 à 4 du mandat faites sur le banc A. Suite : le banc B, puis les corrections.
