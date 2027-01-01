# Audit visuel de janvier 2027

Demandé par le propriétaire le 1er janvier 2027, sur la rc24 (`c9f84196`). Le mandat est `ui-audit-2027-01-prompt.md`. Tout se fait sur la
branche `claude/visual-audit-2027-01`, constats et corrections ensemble.

## Méthode

Deux bancs, aucun matériel réel :

- **Banc A** : un conteneur Arch avec le vrai shell et les vraies apps sur un compositeur sans écran (sway, dessin logiciel). Il montre
  les formes, les textes, les couleurs et les alignements. Il ne montre ni le flou, ni les fenêtres de Hyprland, ni l'extension, ni la
  fluidité.
- **Banc B** : une machine virtuelle avec Omarchy, Hyprland et l'extension (`docs/testing/vm-bench.md`), sans accélération : une image
  toutes les deux secondes environ. Elle montre le vrai bureau, les vraies fenêtres et le flou. Elle ne dit rien d'une durée.

La galerie des composants se refait avec `tests/visual/components.sh` : clair, sombre, contraste renforcé, cinq échelles.

Vu : **S** à l'écran, **T** par un test ou un outil, **M** mesuré, **C** lu dans le code. Niveaux : **P0** travail perdu ou session
impossible ; **P1** une tâche de tous les jours échoue ou trompe ; **P2** gênant, peu clair ou incohérent ; **P3** finition.

## Résultat

45 constats : 0 P0, 0 P1, 21 P2, 24 P3.

Sur les 234 cases du tableau qui s'appliquent, **88 % sont vérifiées** (206), et **78 % de celles-là étaient tenues**
(161) avant correction. 26 ne le sont que par des tests : personne ne les a regardées. Aucune surface n'est déclarée finie : il y manque
les étapes 3 et 4 du § 16.2, et la colonne Performance demande un vrai ordinateur.

`S`, `T` : tenu, avec sa preuve. Un **numéro** : un écart, le constat VQ du même numéro. `?` : non vérifié. `·` : sans objet.

| Surface | Géométrie | Typographie | Couleur | Matière | Symboles | Composants | Mouvement | Interaction | Mots | Disposition | Performance | Session | Apps tierces | Son |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Barre des menus et ses menus | S T | S T | S T | S T | S T | **007** | S T | S T | **024, 036** | S T | ? | S | · | · |
| Dock, ses menus, ses dossiers | S T | S T | **039** | S T | **001** | **007** | S T | S T | S T | S T | ? | S | · | T |
| Bureau et widgets | S T | S T | S T | **026** | S T | S T | T | T | S T | S T | ? | S | · | · |
| Réglages rapides, menus Réseau et Son | **008** | S T | S T | S T | S T | **006** | S T | S T | **024, 038** | **009** | ? | · | · | T |
| Le Fil et bannières | S T | **005** | S T | **004, 034** | S T | **033** | S T | T | S T | **005, 035** | ? | · | · | T |
| Recherche | **030** | S T | S T | S T | **001** | S T | S T | S T | S T | S T | ? | · | · | · |
| Apps (le lanceur) | S T | S T | S T | S T | **001** | S T | S T | S T | S T | S T | ? | · | · | · |
| Vue d'ensemble, Plateaux, sélecteur | S T | S T | **028** | **034** | S T | S T | S T | T | S T | S T | ? | · | · | · |
| Volume, capture, alertes, aide | S T | S T | S T | **002** | S T | **037** | S T | S T | S T | S T | ? | · | · | T |
| José | S T | S T | S T | ? | S T | S T | T | T | S T | S T | ? | · | · | · |
| Réglages | **017, 020, 021, 031** | S T | **015, 016** | · | **019** | **022, 023** | S T | S T | **014, 018, 024** | S T | ? | · | · | T |
| Fichiers | **013** | S T | **010, 011** | · | S T | **027** | T | S T | S T | S T | ? | · | · | T |
| Terminal | S T | S T | S T | ? | **001** | **027** | T | T | S T | S T | ? | · | · | · |
| Visionneuse, Activité, Mémos, Captures | **012** | S T | S T | ? | S T | **027** | T | T | S T | S T | ? | · | · | · |
| Mots de passe | **013** | S T | **003** | · | **001** | S T | T | T | S T | S T | ? | · | · | · |
| Messages, Téléphone, Agenda | **013** | S T | S T | · | **001** | S T | T | T | S T | ? | ? | · | · | ? |
| Store | **013** | S T | S T | · | S T | S T | T | T | S T | ? | ? | · | · | · |
| Fenêtres : titre, capsule, ombre, bord | S T | S T | S T | · | S T | S T | S T | T | S T | **032** | ? | · | S T | · |
| Démarrage, connexion, verrou, mots de passe demandés | S T | S T | S T | **034** | S T | **003** | T | S T | **029** | S T | ? | S | · | · |
| Portail : fichiers, impression, choix d'une app, autorisations | S T | S T | S T | ? | S T | S T | T | S T | **040** | S T | ? | · | S T | · |
| Apps GTK, Qt, Chromium, Firefox | S | S | S T | · | S | · | · | ? | · | **032** | · | · | S T | · |

## Couverture

**Partout la même base** : clair et sombre, échelles 1 et 1,25, français, 1920 × 1080. Puis une fois chacun : anglais, échelle 2, 1366 × 768, contraste
renforcé, transparence réduite, Texte 1,3, densité Dense. Banc A, sauf mention.

| Surface | Regardé | Banc |
|---|---|---|
| Composants partagés | tous, dans leurs états : clair, sombre, contraste renforcé, cinq échelles | A |
| Shell : barre, menus, Réglages rapides, Recherche, Apps, Le Fil, capture, dialogues, José, widgets, écran de sortie | la base et chaque variante une fois | A |
| Dock | la base ; les deux formes ; en bas, à gauche, à droite ; densité Dense ; masquée automatiquement | A, B |
| Ce que seul un événement ouvre : confirmations, avis, reprise de session, demande d'un agent, téléphone comme caméra, choix de l'écran partagé, menus Fichier et Fenêtre, menu « … », choix d'une place, En cours | clair en français à l'échelle 1, sombre en anglais à 1,25 ; ouverts avec de fausses données | A |
| Réglages | les 52 pages en clair et en sombre ; une partie en Dense, 18 à Texte 1,3 | A |
| Apps | clair et sombre, la base | A |
| Messages, Téléphone, Store | sans téléphone relié, sans catalogue | A |
| Portail : ouvrir, enregistrer, imprimer, choisir une app, autoriser | clair en français, sombre en anglais à 1,25 | A |
| Bureau, fenêtres, Dock, Réglages rapides, Recherche, Apps, Le Fil, Vue d'ensemble, sélecteur d'apps | clair et sombre, anglais, 1366 × 768, avec le vrai flou | B |
| Connexion, verrou, demandes de mot de passe (système, trousseau, Git), mise à jour | repos, frappe, mot de passe faux, réussite | B |
| GTK 4, GTK 3, Qt, Chromium, Firefox | la fenêtre, sa barre de titre, clair ou sombre | B |
| La Brume | trois niveaux sur un fond blanc, noir, rayé et sur une image, en clair et en sombre | B |

## Constats

### Fondations et composants

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-001 | P2 | **Cinq icônes d'app sont plus petites que les autres.** Terminal, Messages, Téléphone, Mots de passe et Connect gardent `viewBox="0 0 128 128"` : leur tuile fait 81 % du cadre, les huit autres 87,5 % (amendement du 24 décembre à l'ADR-0040). Cela se voit dans le Dock, Apps et Recherche. | `branding/icons/apps/org.grassfield.{Terminal,Messages,Phone,Passwords,Connect}.svg` | Le même `viewBox` que les autres, et un test qui le tient. | S M | Corrigé (`cb902d4d`) |
| VQ-002 | P3 | **Le liseré de la Brume s'arrête net.** En clair, le trait blanc du haut descend le long des deux côtés puis s'arrête d'un coup à la hauteur du coin : une cassure blanc / gris-vert sur chaque panneau, carte et bannière. | `ui/Grassfield/Ui/Material.qml` (`dewRim`) | Que le trait s'efface dans le coin. | S | Corrigé (`073973ae`) |
| VQ-003 | P3 | **Le champ du mot de passe a un texte indicatif plus sombre que les champs voisins.** | `apps/passwords/qml/`, `apps/preview/qml/PdfView.qml` | La couleur de `TextField`, donnée par les apps. `PasswordField` ne change pas : les contrôles du verrou tiennent sa couleur. | S C | Corrigé (`364f3cd7`, `b9b7f818`) |
| VQ-024 | P3 | **Mots : un même réglage a deux ou trois noms français** : « Mode Avion », « Mode avion », « mode Avion » ; « Mode Économie d'énergie » et « Mode économie d'énergie » ; « US Letter » dans Imprimantes, « Lettre US » à l'impression. | `translations/grassfield_fr.ts` | Un nom par chose. | T C | Corrigé (`e6c2cbba`) |
| VQ-027 | P3 | **Dans une fenêtre en arrière-plan, la loupe de la barre d'outils reste noire** quand les boutons voisins pâlissent (Fichiers, Activité, Visionneuse, Terminal). | `ui/Grassfield/Ui/SearchField.qml` | Le champ d'une barre d'outils pâlit avec elle. | S C | Corrigé (`f5ffcfc2`) |
| VQ-032 | P2 | **Une app trop haute pour l'écran a sa barre de titre sous la barre des menus** (1366 × 768) : on ne peut plus ni la déplacer ni la fermer à la souris. Une app GTK 4 dit sa hauteur minimale après son ouverture ; Hyprland l'agrandit autour de son milieu (FR56). | `compositor/src/Tiling.cpp`, `ClientChrome.cpp`, `core/TopClamp.*` | L'extension tient le haut de la fenêtre sous la barre quand la hauteur minimale grandit. | S M | Corrigé (`096d555a`) |
| VQ-036 | P2 | **Le même mot change de français selon le chemin.** Ouvertes depuis la barre, les Statistiques système disent « CPU » ; ouvertes depuis le menu « … » d'un petit écran, « Processeur », coupé en « Proce… ». Un texte relu pendant le clic d'un contrôle partagé prend la traduction d'un autre fichier : 32 textes du shell peuvent ainsi changer (« En charge » → « Charge », « Dégagé » → « Transparent »). | `ui/i18n/translationloader.h` ; 47 fichiers de `shell/` | Ces textes nomment leur fichier ; `just check-i18n` refuse le prochain qui ne le fait pas. | S C | Corrigé (`792404b1`) |
| VQ-042 | P2 | **Barre de titre hors d'atteinte, l'autre cas.** À 1366 × 768, une app GTK 3 qui demande 733 px de haut (place libre : 671) s'ouvre avec sa barre de titre sous la barre de menus. Ni poignée, ni fermeture. | `compositor/src/ClientChrome.cpp` (`onLeastHeight`), `config/hypr/grassfield/placement.lua` (`fit`) | La place libre est donnée, puis Hyprland rend à la fenêtre sa hauteur minimale autour de son milieu. Le plugin la retient aussi dans ce cas. | C | Corrigé (`deeaee9a`) |

### Shell

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-004 | P2 | **Le Fil : l'ombre des widgets est coupée au carré** à droite et en bas ; un coin sombre dépasse de la carte. Les autres cartes du Fil n'ont pas d'ombre. | `shell/widgets/WidgetHost.qml:91`, `shell/notifications/Feed.qml` | Pas d'ombre dans le Fil, comme ses autres cartes. | S | Corrigé (`ed713714`) |
| VQ-005 | P2 | **Le titre du Fil est tronqué en anglais** (« The Fe… ») dès que « Undo » et la croix sont là ensemble. | `shell/notifications/FeedHead.qml` | Le mot « Calm » cède la place, pas le titre. | S | Corrigé (`2bfeeedb`) |
| VQ-006 | P3 | **Menu Réseau : deux filets l'un sous l'autre** quand la ligne d'état est masquée. | `shell/overlay/NetworkMenu.qml:44` | Un seul filet entre deux groupes, quel que soit ce qui est masqué. | S | Corrigé (`c88232c8`) |
| VQ-007 | P3 | **La pointe du menu du Dock n'a pas de bord** : le filet du menu passe entre elle et lui. | `shell/overlay/DockMenu.qml` | Le bord du menu suit la pointe. | S | Corrigé (`27bf7208`) |
| VQ-008 | P3 | **Menu Son : le titre, le haut-parleur et « Réglages du son… » ont chacun leur bord gauche.** | `shell/overlay/VolumeMenu.qml` | Le titre sur la colonne des lignes. | S C | Corrigé (`ddd0b5ef`) |
| VQ-009 | P3 | **Réglages rapides, Texte à 1,3 : « Mode Avion » passe sur deux lignes** et « Désactivé » touche le bas et le bord droit de la tuile. | `shell/overlay/controlcenter/RadioRow.qml` | La taille du texte tient compte de la hauteur de la tuile. | S | Corrigé (`01e87972`) |
| VQ-025 | P2 | **Un ordre du shell resté sans réponse est perdu.** Quand Hyprland est occupé plus d'une seconde, « flou coupé » n'est jamais renvoyé : en niveau Opaque, le flou continue d'être calculé. Cela arrive sur les ordinateurs sans carte graphique, ceux que ce réglage doit soulager (vu à deux démarrages sur deux de la machine virtuelle). | `shell/platform/Compositor.qml` (`requestSocket`) | Renvoyer l'ordre, avec plus de patience à chaque fois, tant qu'un plus récent ne l'a pas remplacé. | M C | Corrigé (`37d25ec0`) |
| VQ-026 | P2 | **Le menu du bureau porte un halo.** Le flou prend aussi son ombre : un grand rectangle arrondi plus clair, 30 px tout autour du menu, que l'on voit à chaque clic droit sur le bureau. La fiche « À propos de ce fond » passe par la même règle. | `config/hypr/grassfield/windows.lua` (`gf-desktop-menu-blur`) | Le seuil de la règle voisine, celle de la barre des menus : au-dessus de l'ombre, au-dessous de la Brume la plus claire. | S C | Corrigé (`4e6e9097`) |
| VQ-028 | P2 | **Vue d'ensemble : les anneaux de sélection n'ont jamais la couleur de la ligne d'horizon.** Le calcul du contraste reçoit un texte (« #27723F ») au lieu d'une couleur : aucun rapport n'est atteint. Les bureaux prennent toujours la couleur du texte, et les fenêtres toujours deux lignes, même sur un fond presque noir où une seule se voit (§ 12.13). Le test donnait de vraies couleurs à la fonction. | `shell/overview/DesktopRow.js` (`contrast`, `windowRing`) | Lire aussi une couleur écrite en texte ; le test passe les jetons tels quels. | S C | Corrigé (`10afc639`) |
| VQ-030 | P2 | **Recherche, densité Dense : les deux lignes d'un résultat touchent l'anneau de sélection.** La ligne fait 36 px pour 32 px de texte ; à Texte 1,3, le texte déborde. L'icône rétrécit, mais le texte reste où il était : l'écart double. | `ui/tokens/tokens.json` (`search.rowHeight`, `search.rowTextInset`) | Un plancher de densité pour une ligne de deux lignes de texte, et le retrait du texte calculé depuis l'icône. La densité Confort ne change pas. | S M | Corrigé (`d561379d`) |
| VQ-033 | P3 | **Le Fil : trois boutons à coins peu arrondis** (« Annuler », « Ouvrir la journée », « Résumer… ») parmi des capsules. | `shell/notifications/FeedHead.qml`, `FeedDay.qml` | La forme des autres boutons du Fil. | S C | Corrigé (`c96014ff`) |
| VQ-035 | P2 | **Le volume recouvre le titre d'une bannière.** La capsule de la barre tombe à la place de la première bannière ; on lit l'une à travers l'autre. L'ancienne carte, elle, faisait descendre les bannières. | `shell/notifications/Banners.qml`, `shell/menubar/MenuBar.qml` | Les bannières descendent sous la capsule, puis remontent. | S | Corrigé (`7b49f269`) |
| VQ-037 | P3 | **Téléphone comme caméra : le bouton principal n'est pas au bout.** « Nouveau code » puis « Fermer », quand toutes les autres feuilles finissent par l'action. | `shell/overlay/PhoneCameraPanel.qml` | « Fermer » d'abord, l'action au bout. | S C | Corrigé (`df704806`) |
| VQ-038 | P3 | **Réglages rapides : « undefined » sous les tuiles** en session de développement, à la place de « dév. : non appliqué ». | `shell/overlay/QuickSettings.qml` (`showDevNote`) | La phrase, quand l'appel n'en donne pas. | S C | Corrigé (`3949148d`) |
| VQ-039 | P2 | **Dock masquée automatiquement : sa ligne ne se voit plus.** En apparence claire sur le fond de nuit, dès qu'une fenêtre est ouverte, la Dock qui revient trace sa ligne, ses repères et ses séparateurs en vert sombre sur du presque noir. On ne sait plus quelles apps sont ouvertes. Elle ignore ce qu'elle a dessous et suit l'apparence du système. | `shell/dock/Dock.qml` (`wallpaperOnly`) | Regarder si une fenêtre passe vraiment dessous ; sinon, la teinte se règle sur le fond d'écran, comme pour la Dock fixe. | S C | Corrigé (`9dd4973a`) |

### Apps

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-010 | P2 | **Fichiers, galerie : le panneau d'aperçu s'arrête avant ses boutons.** Ils sont sur une bande blanche, sans filet, sous un panneau vert pâle. | `apps/files/qml/PreviewPane.qml` (`actions`) | Le fond du panneau jusqu'en bas. | S | Corrigé (`4c08e9c7`) |
| VQ-011 | P3 | **« Afficher plus » pâlit avec la fenêtre** quand une autre est au premier plan, alors que le reste du contenu ne change pas : presque illisible. | `apps/files/qml/PreviewPane.qml:348` | `dimsWithWindow: false` : ce n'est pas un bouton de la barre d'outils. | S C | Corrigé (`4c08e9c7`) |
| VQ-012 | P3 | **Visionneuse : 12 px entre les groupes de sa barre d'outils et au bord**, 8 dans les autres apps. | `apps/preview/qml/Viewer.qml` | `window.itemsGap`. | M | Corrigé (`824727e4`) |
| VQ-013 | P3 | **Les barres latérales n'ont pas la même marge** : 18 px dans Réglages et Fichiers, 16 dans Mots de passe et Messages, 10 dans la Store. | `apps/store/qml/Sidebar.qml`, `apps/passwords/qml/Main.qml`, `apps/messages/qml/Main.qml` | Une seule marge, un seul jeton. | M | Corrigé (`ac2551cc`) |

### Réglages

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-014 | P2 | **Date et heure ne dit rien quand son service ne répond pas** : des lignes vides, des réglages grisés, aucune explication (`docs/specs/ui.md`, États). | `apps/settings/qml/DateTimePage.qml` | La phrase des autres volets. | S C | Corrigé (`8653e443`) |
| VQ-015 | P2 | **Deux cadres ont un filet noir (blanc en sombre)** au lieu du gris des séparateurs : « Essayez sur ce dossier » (Souris, Trackpad) et la feuille de disposition des écrans. | `apps/settings/qml/ClickGroup.qml:88`, `apps/settings/qml/ArrangeSheet.qml:181` | La couleur du séparateur avec son opacité, et un contrôle qui refuse la couleur seule. | S C | Corrigé (`3cdd7319`) |
| VQ-016 | P3 | **Curseur désactivé : ses deux étiquettes restent noires** alors que la ligne est grisée. | `apps/settings/qml/LabelledSlider.qml` | Les griser avec lui. | S | Corrigé (`23b818a9`) |
| VQ-017 | P3 | **Clavier, en français : « Désactivée » et « Lente » se touchent presque** (4 px). | `apps/settings/qml/LabelledSlider.qml` | Un écart lisible entre deux étiquettes voisines. | S M | Corrigé (`23b818a9`) |
| VQ-018 | P3 | **Un raccourci s'écrit de deux façons** : « Super + Alt + 9 » et « Super + F5 » ici, « Super+Alt+8 » partout ailleurs (R-7.6). | `AccessibilityDisplayPage.qml:91`, `AccessibilityScreenReaderPage.qml:77` | `shortcutKeys.keys()`, comme Zoom. | S C | Corrigé (`c87d9c76`) |
| VQ-019 | P3 | **Stockage ne prend pas les symboles de Fichiers** pour Bureau, Musique et Vidéos (R-4.9.2). | `apps/settings/qml/StoragePage.qml:62` | Les mêmes. | S C | Corrigé (`c0df7079`) |
| VQ-020 | P3 | **Fond d'écran : l'aperçu et sa carte débordent de 4 px** de chaque côté de la colonne. | `apps/settings/qml/WallpaperPage.qml` | La marge des autres volets. | S M | Corrigé (`ea353569`) |
| VQ-021 | P3 | **Souris et Trackpad : le premier bloc est 12 px plus près du titre** que dans les autres volets. | `apps/settings/qml/` (`GestureHeader`) | L'écart commun. | M | Corrigé (`de82e74d`) |
| VQ-022 | P3 | **VPN : une boîte grise vide** quand le service manque. | `apps/settings/qml/VpnPage.qml` | Ne pas montrer un groupe sans ligne. | S | Corrigé (`8653e443`) |
| VQ-023 | P3 | **Un service absent se dit sous quatre formes** : 13 px dans la colonne, 11 px sous un groupe, centré dans une boîte, note. | Réseau, Écrans, VPN, Imprimantes, Empreinte, Wi-Fi, Bluetooth | `StateMessage` en tête de colonne, partout. | S | Corrigé (`8653e443`) |
| VQ-031 | P2 | **Réglages, densité Dense : l'anneau d'une image choisie sort de sa carte**, et les légendes (« Sombre », « Rapide ») sont posées sur le filet. Il reste 2 px autour de tout contrôle plus haut qu'un bouton. | `apps/settings/qml/SettingsRow.qml` (`controlPad`) | Un contrôle plus haut qu'un bouton garde la marge du texte. | S M | Corrigé (`0ef090ab`) |

### Session

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-029 | P2 | **En 12 heures, quatre horloges affichent 24 heures.** Le verrou dit 17:44 quand la barre des menus dit 5:44 PM : Qt lit « h » de 0 à 23 dès que le format n'a pas AM/PM. Même chose pour l'écran de connexion, l'économiseur, sa vignette dans Réglages, et la barre des menus quand « Afficher AM/PM » est coupé. Le test vérifiait le format, pas l'heure écrite. | `ui/Grassfield/Ui/LockClock.qml`, `shell/menubar/MenuBar.qml`, `shell/saver/SaverView.qml`, `apps/settings/qml/SaverThumbnail.qml` | Une règle partagée écrit l'heure de 1 à 12 (`ClockHours.hour12`). Le verrou et la connexion la dessinent : relecture R12. | S T | Corrigé (`a3a59c51`, `1312d023`) |
| VQ-034 | P2 | **Ce qui s'efface floute ce qui l'entoure.** Une demande de mot de passe qui se ferme floute tout l'écran un instant ; une bannière et le sélecteur d'apps s'entourent d'un halo gris de 20 px. Hyprland fond l'image de la surface partie et floute aussi son ombre et son voile. | `config/hypr/grassfield/windows.lua` (`gf-shell-blur`) | Un seuil entre l'ombre et la Brume la plus claire ; un autre pour les demandes de mot de passe, à cause de leur voile. | S C | Corrigé (`62bec283`) |
| VQ-040 | P3 | **Impression, en français : l'état des imprimantes est coupé.** « Les imprimantes ne réponden… » : le mot qui dit ce qui ne va pas manque. « Aucune imprimante disponible » perd aussi sa fin. | `translations/grassfield_fr.ts` (`PrintSheet`) | « Imprimantes injoignables », « Aucune imprimante » ; un test mesure les choix français de la feuille dans leur champ. | S M | Corrigé (`35bc088b`) |
| VQ-041 | P2 | **Apps GTK : la ligne choisie est bleue.** La liste active, le texte choisi dans une zone de texte ou un champ numérique, la ligne choisie sous le pointeur gardent le bleu de GTK, à côté de traits verts. Vu dans la démo de GTK 3 ; GTK 4 a les mêmes règles. Le test ne montrait ni liste active ni zone de texte. | `ui/tools/gen-gtk-themes.py` (`gtk3_css`, `gtk4_css`) | Le thème reprend les règles plus précises de GTK, par rôle. Un test lit les feuilles de GTK installées et refuse un bleu oublié. | S C | Corrigé (`b80dafb9`) |
| VQ-043 | P2 | **Écran d'arrêt et de démarrage : l'arc d'attente ne s'affiche jamais.** On voit la marque seule, immobile, pendant toute l'attente (depuis Omarchy 4.6, surtout à l'arrêt et au redémarrage : son écran de départ est le sien). Plymouth prend les images `throbber-` pour l'animation de fin quand le thème n'en a pas d'autre, et ne montre alors rien pendant l'attente. | `packaging/plymouth/grassfield.plymouth` | Le thème dit qu'il n'a pas d'animation de fin. L'arc tourne, et la fin n'attend plus un tour complet. | S C | Corrigé (`10f0e800`) |
| VQ-044 | P3 | **Mot de passe : les points se touchent.** Dans tous les champs (connexion, verrouillage, demandes, Réglages), un pixel les sépare et le curseur colle au dernier. Au démarrage, aucun écart, et le premier point bute contre l'arrondi du champ. | `ui/Grassfield/Ui/PasswordField.qml`, `ui/Grassfield/Ui/Field.qml`, `packaging/plymouth/build.sh`, `ui/tokens/tokens.json` | Un écart commun entre les points (`control.passwordDotGap`), repris par le thème de démarrage. | S C | À corriger |
| VQ-045 | P2 | **Connexion : texte à franges orange et bleues.** La session et l'écran de verrouillage dessinent leur texte en gris (ADR-0003). L'écran de connexion n'a pas reçu ce réglage : ses lettres et ses points ont des bords colorés. | `packaging/greetd/greeter` | L'écran de connexion reçoit le même réglage que la session. | S M C | Corrigé (`a91b22e2`) |

### Captures

Avant et après, recadrées, dans `docs/testing/shots/ui-audit-2027-01/` : VQ-001, 004, 006, 007, 008, 014, 022, et 026 à 040. Les autres constats ont
un test qui échouait avant la correction.

### Regardé, et laissé tel quel

- Le bouton d'un curseur désactivé reste blanc : décidé (U18, 5 novembre).
- L'écran de sortie est uni : décidé (ADR-0040, ID-10).
- Les couleurs proches de Bureau et Documents dans Stockage : palette du § 2.1, et chaque ligne dit son nom et sa taille.
- « Défaire » dans l'éditeur de disposition, « Annuler » partout ailleurs : il est à côté d'un bouton « Annuler ».
- Vue d'ensemble presque noire au niveau Opaque : décidé (`overview.backdropOpacityOpaque`, § 4.2).
- Une fenêtre qui grisait en s'ouvrant, sur le banc B : Hyprland grise une app qui tarde à répondre. C'est la lenteur du banc.
- En sombre, « Supprimer » est d'un rose presque blanc : la couleur du texte de danger de la palette v2 (1er décembre), et le mot le dit.
- Sur le banc B, avec le flou, un panneau ouvert sur une fenêtre est redessiné pendant une minute : une image y prend 4 à 6 s, et Qt avance une
  animation d'un pas fixe par image. Elle finit : 0 image ensuite, avec le panneau encore ouvert. Rien ne se redessine au repos.
- Trouvé en passant, hors du visuel : `tests/ci/connect_off.py` échoue sur `main` (une liste de mots dans `shell/jose/Known.js`) et ni `just` ni la CI ne
  le lance ; un mutant de `tests/security/mutate_authdialog.sh` ne trouve plus son texte dans `AuthDialogModel.qml`. À corriger à part.
- Les dossiers bleus : le thème d'icônes de la décision Q-154.
- Un mémo ouvert fait travailler Hyprland tant que son curseur clignote : le flou derrière lui est une règle écrite (les mémos peuvent être
  translucides). Sans carte graphique, cela prend trois cœurs. À mesurer sur le portable, avec P1.
- Un voile resté sur une icône du Dock après le départ du pointeur : le pointeur du banc A disparaît sans le dire. Rien de tel avec celui du banc B.

## Mouvement

Les durées, les courbes et les formes réduites sont tenues par les contrôles (`motion_curves.py`, 184 animations ; `retarget.py` ;
`tst_motionroles` ; `tst_reducemotion`). Les mouvements du shell ont aussi été regardés image par image, **ralentis douze fois** : toutes les durées
multipliées, rien d'autre. C'est leur forme qui est vue, pas leur cadence.

| Geste (§ 8) | Vu au ralenti | Tenu par |
|---|---|---|
| Menus | ouverture immédiate, fondu de sortie | `tst_popupmenu`, `tst_menupopup` |
| Réglages rapides, José, Horloges, Le Fil | entrée et sortie par le même chemin | `tst_panelmotion`, `tst_motionroles` |
| Recherche, Apps | entrée, sortie | `tst_panelmotion` |
| Bannière | entrée, sortie, la pile qui descend | `tst_bannersblur`, `tst_motionroles` |
| Volume dans la barre | entrée, sortie (**035**) | `tst_motionroles` |
| Feuille de Réglages | vient du bord haut, repart par là, son voile en fondu | `tst_motionroles` |
| Dock masquée | glisse ; son retour quand on coupe le réglage est immédiat, c'est écrit | `tst_dockfeel` |
| Survol et infobulle du Dock | le voile dans l'image où le pointeur arrive, puis un fondu ; l'infobulle part avec lui | `tst_hoverrule`, `tst_tooltipdismiss` |
| Lancement | état appuyé, puis le trait | `tst_docklaunch`, `tst_dockindicators` |
| Clair vers sombre | une seule image, shell et apps ensemble | `tst_appearanceswitch` |
| Ouverture d'une fenêtre, avec Réduire les animations | sur le banc B : un fondu sans saut | `SproutTest` |
| **Réduire les animations** : Réglages rapides, menu Grassfield, Recherche, Apps, Le Fil, bannière, volume, Dock | un fondu sur place, sans déplacement, fini en 100 ms | `tst_reducemotion` |
| Vue d'ensemble | l'ordre d'entrée seulement : bande, bureau, noms | `tst_overviewmotion`, `OverviewTest` |
| Goutte, Pousse, Pli et retour | non vu : ils sont à l'extension, et la machine virtuelle dessine une image toutes les trois secondes | `DropTest`, `SproutTest`, `FoldTest`, `MinimizeTest` |
| Changer de bureau, avancement, alerte, mot de passe faux | non vu | `tst_minimized`, `tst_horizonprogress`, `tst_dockattention`, `tst_shakecue` |

À faire sur le portable : `just gate-frames --real`.

## Côte à côte

`=` : la même pièce partagée, même mesure. Un **numéro** : le constat. Le reste est un écart voulu, avec sa règle.

| App | Titre et capsule | Barre d'outils | Barre latérale | Champs, boutons | Menus, feuilles | Sélection, focus | États vides | Mots |
|---|---|---|---|---|---|---|---|---|
| Réglages | = | = | = (**013**) | = (**016**, **017**) | = | = | **014**, **022**, **023** | **018**, **024** |
| Fichiers | = | **027** | = (**013**) | = (**010**, **011**) | = | = | = | = |
| Terminal | = | **027** | sans | = | = | couleurs du terminal (ADR-0102) | = | = |
| Visionneuse | = | **012**, **027** | = | = | = | = | = | = |
| Activité | = | **027** | = | = | = | = | = | = |
| Mémos | bandeau de papier, coins carrés (ADR-0051) | sans | sans | = | = | = | = | = |
| Captures | = | = | sans | = | = | = | = | = |
| Mots de passe | = | = | **013** | **003** | = | = | = | = |
| Messages | = | = | **013** | = | = | = | = (sans téléphone) | = |
| Store | = | = | **013** | fonds par catégorie (ADR-0107) | = | = | = (sans catalogue) | = |

### Ce que les autres publient, et ce que nous n'avions pas vérifié

Lu pour trouver nos oublis ; aucune de ces valeurs n'entre dans un jeton.

- **Un élément qui prend le focus n'est jamais caché par une barre** ([WCAG 2.2, 2.4.11](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html)) :
  Réglages fait défiler jusqu'à lui (`SettingsPage.qml`, `reveal`). Aucun test commun aux apps : à ajouter au contrôle A1.
- **Une infobulle se ferme sans bouger le pointeur et reste quand on la survole** ([WCAG 2.2, 1.4.13](https://www.w3.org/WAI/WCAG22/Understanding/content-on-hover-or-focus.html)) :
  les nôtres partent à un clic, pas à Échap. Idée pour après la 1.0 (Q-163), pas un constat.
- **Tout champ se remplit avec un clavier à l'écran, et chaque écran se lit sans le voir** ([GNOME, Accessibility](https://developer.gnome.org/hig/guidelines/accessibility.html)) :
  non vérifié ici.
- Contraste de 4,5:1 pour le texte et de 3:1 pour les symboles, cibles de 24 px : nos portes A2 et R-5.4.3 ont les seuils de WCAG 2.2 AA.
- Lus aussi, sans rien y trouver de plus à vérifier : [Android et Material](https://developer.android.com/design/ui/mobile/guides/foundations/accessibility),
  [Windows](https://learn.microsoft.com/windows/apps/design/accessibility/accessibility-overview), [Apple](https://developer.apple.com/design/human-interface-guidelines/accessibility.md).

## Non vérifié

- La fluidité et le coût (P1, P2, P3, P5), un vrai écran, plusieurs écrans, 1920 × 1080, l'échelle 2, la densité Dense, un lecteur
  d'écran : le portable du propriétaire.
- Le mouvement à sa vitesse, les apps GTK, Qt, Chromium et Firefox dans une session, Messages et Téléphone avec un téléphone relié, le
  Store avec son catalogue, le Dock à gauche et à droite.
- Le vrai flou sous José, le Terminal, la Visionneuse, le volume et la luminosité : vus sans lui.
- L'écran de connexion, les demandes de mot de passe et l'alerte d'extinction dans une vraie session.
- Ce que le verrou et les demandes de mot de passe dessinent après VQ-002, 003, 027 et 029 (R12) : pas encore relu par quelqu'un d'autre.
- Les tests qui demandent une session imbriquée (couches `nested` et `visual`), `check-secrets`.

## Ce que le propriétaire doit regarder

1. Les captures candidates : `tests/visual/matrix.sh --scales "1 1.25"`, puis comparer `.dev/visual/matrix/` avec la version
   précédente. Les surfaces touchées : Dock et son menu, menus Réseau et Son, Réglages rapides, Le Fil, menu du bureau, Vue d'ensemble,
   Réglages (Souris, Trackpad, Fond d'écran, Date et heure, Stockage, Bureau et Dock), Fichiers en galerie, barres latérales.
2. La fluidité, sur secteur puis sur batterie : `just gate-frames --real`.
3. Le verrou et une demande de mot de passe, en clair et en sombre : le texte indicatif du champ, l'heure sans AM/PM, le bord du panneau.

## Où on en est

**L'audit n'est pas complet.** Les 29 constats sont corrigés, mais tout n'a pas été regardé. Par partie du mandat :

| Partie | Fait | Manque |
|---|---|---|
| 1. Inventaire | les surfaces, par groupes | une ligne par surface avec ses états, le banc et le scénario |
| 2. Fondations | les contrôles existants ; police, symboles, couleurs, espaces et ombres vus à l'écran | la Brume aux trois niveaux sur chaque fond ; `tests/compositor/window_edge.sh` |
| 3. Composants | la galerie, à cinq échelles, en clair, en sombre et en contraste renforcé | rien |
| 4. Shell | les surfaces principales | le Dock à gauche et à droite, 1920 × 1080, échelle 2, densité Dense, un scénario pour chaque surface |
| 5. Apps et Réglages | 52 volets, les apps | les volets dans l'autre apparence ; Messages et Téléphone avec un téléphone ; la Store avec son catalogue |
| 6. Session et autres | bureau et verrou | connexion, demandes de mot de passe, portail, mises à jour, apps GTK, Qt, Chromium et Firefox |
| 7. Mouvement | tenu par les tests | rien n'a été regardé image par image |
| 8. Entre les surfaces | le tableau des apps, les sources publiques | le coût, sur une vraie machine |
| 9. Corriger | 29 constats sur 29 | rien |
| 10. Clore | ce document, § 16.3, la liste du propriétaire | la relecture R12, les captures candidates |

La pull request reste en brouillon.

Reprendre par : la partie 6 sur le banc B (connexion, demandes de mot de passe, portail, apps tierces), puis la base des parties 4 et 5 en
1920 × 1080.
