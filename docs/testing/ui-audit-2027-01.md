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

58 constats : 0 P0, 1 P1, 29 P2, 28 P3.

Sur les 234 cases du tableau qui s'appliquent, **92 % sont vérifiées** (215), et **73 % de celles-là étaient tenues**
(157) avant correction. 22 ne le sont que par des tests : personne ne les a regardées. Aucune surface n'est déclarée finie : il y manque
les étapes 3 et 4 du § 16.2, et la colonne Performance demande un vrai ordinateur.

`S`, `T` : tenu, avec sa preuve. Un **numéro** : un écart, le constat VQ du même numéro. `?` : non vérifié. `·` : sans objet.

| Surface | Géométrie | Typographie | Couleur | Matière | Symboles | Composants | Mouvement | Interaction | Mots | Disposition | Performance | Session | Apps tierces | Son |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Barre des menus et ses menus | S T | S T | S T | S T | S T | **007** | S T | **053** | **024, 036** | S T | ? | S | · | · |
| Dock, ses menus, ses dossiers | S T | S T | **039** | S T | **001** | **007** | S T | S T | S T | S T | ? | S | · | T |
| Bureau et widgets | S T | S T | S T | **026** | S T | S T | T | T | S T | S T | ? | S | · | · |
| Réglages rapides, menus Réseau et Son | **008** | S T | S T | S T | S T | **006** | S T | S T | **024, 038, 056** | **009** | ? | · | · | T |
| Le Fil et bannières | S T | **005** | S T | **004, 034** | S T | **033** | S T | T | S T | **005, 035** | ? | · | · | T |
| Recherche | **030** | S T | S T | S T | **001** | S T | S T | S T | S T | S T | ? | · | · | · |
| Apps (le lanceur) | S T | S T | S T | S T | **001** | S T | S T | S T | S T | S T | ? | · | · | · |
| Vue d'ensemble, Plateaux, sélecteur | S T | S T | **028** | **034, 046, 047** | S T | S T | S T | S T | S T | S T | ? | · | · | · |
| Volume, capture, alertes, aide, miniature | S T | S T | S T | **002, 048** | S T | **037** | S T | **058** | S T | S T | **054** | · | · | T |
| José | S T | S T | S T | S T | S T | S T | T | T | S T | S T | ? | · | · | · |
| Réglages | **017, 020, 021, 031** | S T | **015, 016** | · | **019** | **022, 023** | S T | S T | **014, 018, 024** | S T | ? | · | · | T |
| Fichiers | **013** | S T | **010, 011** | · | S T | **027** | T | S T | S T | S T | ? | · | · | T |
| Terminal | S T | S T | S T | · | **001** | **027** | T | T | S T | S T | ? | · | · | · |
| Visionneuse, Activité, Mémos, Captures | **012** | S T | S T | S T | S T | **027** | T | T | S T | S T | ? | · | · | · |
| Mots de passe | **013** | S T | **003** | · | **001** | S T | T | T | S T | S T | ? | · | · | · |
| Messages, Téléphone, Agenda | **013** | S T | S T | · | **001** | S T | T | S T | S T | **051** | ? | · | · | T |
| Store | **013** | S T | S T | · | S T | S T | T | **052** | S T | S T | ? | · | · | · |
| Fenêtres : titre, capsule, ombre, bord, dispositions | S T | S T | S T | **055** | **050** | S T | S T | S T | S T | **032, 042** | ? | · | S T | · |
| Démarrage, connexion, verrou, mots de passe demandés | **044** | **045** | **049** | **034** | S T | **003** | **043** | **057** | **029** | S T | ? | S | · | · |
| Portail : fichiers, impression, choix d'une app, autorisations | S T | S T | S T | S T | S T | S T | T | S T | **040** | S T | ? | · | S T | · |
| Apps GTK, Qt, Chromium, Firefox | S | S | **041** | · | S | · | · | S | · | **032, 042** | · | · | S T | · |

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
| Messages, Téléphone, Connecter | avec un téléphone simulé : conversations, appel reçu, en cours, hors de portée ; et sans téléphone | A |
| Store | avec le catalogue d'Arch, clair et sombre : accueil, catégorie, fiche, recherche ; et sans catalogue | A |
| Batterie pleine, faible, critique ; luminosité ; musique en cours | avec une fausse batterie et un faux lecteur | A |
| Portail : ouvrir, enregistrer, imprimer, choisir une app, autoriser | clair en français, sombre en anglais à 1,25 | A |
| Bureau, fenêtres, Dock, Réglages rapides, Recherche, Apps, Le Fil, Vue d'ensemble, sélecteur d'apps | clair et sombre, anglais, 1366 × 768, avec le vrai flou | B |
| Démarrage et arrêt | le thème de Plymouth, dessiné par Plymouth : attente, mot de passe du disque, arrêt | B |
| Connexion (un ou deux comptes), verrou, demandes de mot de passe (système, trousseau, Git), mise à jour | repos, frappe, mot de passe faux, réussite | B |
| José, volume, Plateaux | avec le vrai flou, sur une image chargée | B |
| Écran figé d'une capture, partie d'une fenêtre, assombrissement avant la veille, marques du pointeur, éclair du bord, bande de dispositions, fenêtres jointes | à leur place, clair, anglais | B |
| Deux écrans (échelles 1 et 2) | barres, Docks, fenêtres, Vue d'ensemble, Recherche, Apps, verrou ; un écran débranché, rebranché, ajouté pendant le verrou | B |
| Lecteur d'écran (Orca, en français) | Fichiers, Réglages, Store, Activité, Mémos, Terminal, Visionneuse, Mots de passe ; menus de la barre, Réglages rapides, Recherche, Apps, Émojis, capture ; demande de mot de passe et verrou | A, B |
| GTK 4, GTK 3, Qt, Chromium, Firefox | la fenêtre, sa barre de titre, clair ou sombre | B |
| La Brume | trois niveaux sur un fond blanc, noir, rayé et sur une image, en clair et en sombre | B |

## Inventaire

Une ligne par surface. « Banc » dit où elle a été vue ; « aucun », qu'aucun banc ne la montre. « Capture » est le scénario ou le script de `tests/visual/`
qui la prend ; « aucune » : pas encore. Les mouvements sont plus bas, les composants dans la galerie (`tests/visual/components.sh`).

**Barre des menus et panneaux**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Barre des menus | repos, survol, ouvert, fond clair, sombre ou chargé, sous une fenêtre, trop étroite | A B | `menubar` |
| Menu Grassfield | repos, survol, sélection au clavier, désactivé | A B | `systemmenu` |
| Menu de l'app, et ses menus Fichier et Fenêtre | repos, survol, sélection au clavier, désactivé, sans app | A B | `appmenu` |
| Menus publiés par une app | repos, survol, sélection au clavier, désactivé | A (vide) | `flow-lib` |
| Menu d'un élément d'état | repos, survol, sélection au clavier, désactivé | A (vide) | `menubar-status` |
| Menu « … » des éléments cachés | repos, survol, sélection au clavier, désactivé | A | aucune |
| Réglages rapides | repos, survol, actif, désactivé, détail, attente | A B | `controlcenter`, `controlcenter-detail`, `controlcenter-reopen` |
| Son | repos, muet, sans sortie | A B | aucune |
| Réseau | repos, survol, sélection au clavier, désactivé, hors ligne, attente | A B | aucune |
| Batterie | repos, survol, sélection au clavier, désactivé, charge, faible, critique | A | aucune |
| Lecture en cours | repos, pause, sans pochette | A | aucune |
| Clavier | repos, survol, sélection au clavier, désactivé | A | `flow-inputsource` |
| Rester éveillé | repos, survol, sélection au clavier, désactivé, actif | A | aucune |
| Horloges | repos, vide | A | aucune |
| État du système | repos | A | aucune |
| Usage des agents | repos, vide | A | aucune |
| Partage d'écran en cours | repos, survol, sélection au clavier, désactivé | A | aucune |
| Micro ou caméra en service | repos, survol, sélection au clavier, désactivé | A | aucune |
| En cours (capsule et panneau) | avance, fin, erreur, plusieurs | A | `ongoing-capsule` |
| José, et José à côté | accueil, attente, réponse, erreur, sans modèle | A B (accueil) | aucune |

**Dock, bureau et fenêtres**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Dock, ligne d'horizon | repos, survol, appui, ouvert, lancement, attention, glisser, caché | A B | `dock` |
| Dock, étagère, et à gauche ou à droite | les mêmes | A B | `dock-macos` |
| Menu d'un élément du Dock | repos, survol, sélection au clavier, désactivé | A B | aucune |
| Dossier du Dock | repos, survol, vide | A B | `dock-stacks` |
| Infobulle du Dock | visible | A B | `dock` |
| Bureau et ses icônes | repos, survol, sélection, renommer, glisser | A B | `menubar` |
| Menu du bureau | repos, survol, sélection au clavier, désactivé | A B | `desktop-menus` |
| Widgets du bureau | repos, modification, vide, hors ligne | A | `widgets-blur` |
| Fond d'écran | jour, soir, nuit, couleur, image, vidéo, en ligne | A B | `wallpaper` |
| Titre, capsule, bord et ombre d'une fenêtre | active, inactive, survol, appui, agrandie | B | `titlebar` |
| Choix d'une place au survol du bouton | repos, survol, désactivé | A | aucune |
| Proposition pour la place libre | repos, survol | A | aucune |
| Vue d'ensemble | repos, survol, sélection, glisser, vide | A B | `overview`, `overview-desktops` |
| Plateaux | repos, survol, couverts par une fenêtre | B | `plateaus` |
| Sélecteur d'apps | repos, sélection, une seule app | B | aucune |
| Mise en Place, et l'enregistrer | repos, vide, erreur | A | aucune |
| Éditeur de dispositions | repos, désactivé | B | aucune |
| Bande de dispositions, pendant un glisser | repos, zone visée | B | aucune |
| Onglet de fenêtres réunies | repos, choix d'une disposition | B | aucune |
| Miniature vivante | repos, survol | B | aucune |
| Choisir une partie d'une fenêtre | zone | B | aucune |
| Marques du pointeur (clic, le retrouver) | visible | B | aucune |
| Écran de veille | image | A | aucune |
| Curseurs | flèche, main, texte, attente, redimensionner | B (flèche, main, texte) | aucune |

**Recherche, Apps, notifications**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Recherche | vide, résultats, sélection, aucun résultat, attente | A B | `search` |
| Apps | repos, survol, sélection, recherche, aucun résultat | A B | `apps` |
| Le Fil | repos, vide, groupe, Calme | A B | `notificationcenter` |
| Bannière | repos, survol, actions, réponse, pile | A B | `notificationcenter` |
| Volume, luminosité, clavier | niveau, muet | A B | `osd-inputsource` |
| Capture : la barre | repos, sélection, zone, compte à rebours | A | `capture-suite` |
| Capture : la vignette | repos | B | `capture-suite` |
| Capture : dessiner sur l'écran | repos, désactivé | A | `capture-suite` |
| Capture : l'écran figé | zone, loupe | B | `capture-suite` |
| Éclair du bord de l'écran (alerte) | visible | B | aucune |
| Emoji et caractères | repos, recherche, sélection, vide | A | aucune |

**Dialogues du shell**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Éteindre, redémarrer, veille | repos, focus, bouton par défaut | A | aucune |
| Confirmer, avec ou sans compte à rebours | repos, focus, bouton par défaut, destructif | A | aucune |
| Avis | repos, focus, bouton par défaut | A | `degraded-notice` |
| À propos d'une app | repos, focus, bouton par défaut | A | aucune |
| Arrêter une app | repos, sélection, ne répond pas | A B | aucune |
| Raccourcis clavier | repos, recherche | A | aucune |
| Aide | repos, page | A | aucune |
| Reprendre la session | liste, sans document | A | aucune |
| Écran sans fil | recherche, aucun écran, erreur | A | aucune |
| Demande d'un agent | repos, focus, bouton par défaut | A | aucune |
| Téléphone utilisé comme caméra | attente, relié, arrêté, erreur | A | aucune |
| Choix de l'écran à partager | repos, sélection, vide | A | aucune |
| Quoi de neuf | repos | A | aucune |

**Session**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Démarrage et arrêt (Plymouth) | attente, demande du mot de passe du disque | B | aucune |
| Connexion | repos, frappe, vérification, mot de passe faux, plusieurs comptes | A B | aucune |
| Verrou | repos, frappe, vérification, mot de passe faux, bloqué | B | `lock` |
| Demande de mot de passe (système) | repos, frappe, vérification, faux, détails | A B | aucune |
| Demande de mot de passe (trousseau, Git, SSH) | repos, frappe, nouveau mot de passe, faux | A B | aucune |
| Écran de sortie | attente | A | aucune |
| Mode sans échec | repos | A | aucune |
| Assombrir avant la veille | visible | B | aucune |

**Portail et apps tierces**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Ouvrir et enregistrer un fichier | repos, sélection, vide, remplacer | A | aucune |
| Imprimer | repos, sans imprimante | A | aucune |
| Choisir une app | repos, sélection, vide | A | aucune |
| Autorisation (caméra, position, fond, capture) | repos, focus, bouton par défaut | A | aucune |
| Clé d'accès : la question | repos, plusieurs comptes | A | aucune |
| Une app GTK 4 | repos, sombre | B | aucune |
| Une app GTK 3 | repos, sombre | B | aucune |
| Une app Qt | repos, sombre | B | aucune |
| Chromium et Firefox | repos, sombre, plein écran | B | aucune |

**Apps**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Fichiers | icônes, liste, colonnes, galerie, sélection, vide, attente, erreur, inactive | A B | `files` |
| Visionneuse, Coup d'œil | image, texte, PDF, sans aperçu | A | `flow-preview` |
| Mémos | repos, vide, replié, translucide | A B | aucune |
| Messages | sans téléphone, conversations, premier message, hors de portée | A | aucune |
| Téléphone | sans téléphone, appel reçu, en cours, clavier, journal | A | aucune |
| Mots de passe | verrouillé, liste, sélection, modification, vide | A | aucune |
| Activité | liste, sélection, graphiques, inactive | A | aucune |
| Store | accueil, catégorie, fiche, recherche, sans catalogue | A | aucune |
| Terminal | repos, onglets, sélection, recherche, inactive | A B | aucune |
| Captures : l'éditeur | repos, annotation, rogner | A | aucune |
| Agenda | jour, semaine, mois, vide | A | aucune |
| À propos de Grassfield | repos | A | aucune |

**Réglages** : tous vus sur le banc A, en clair et en sombre. Capture : `settings` (Apparence) ; les autres, aucune.

| Page | États vus | Page | États vus |
|---|---|---|---|
| Wi-Fi | désactivé, recherche, aucun réseau, erreur | Bluetooth | désactivé, recherche, aucun appareil |
| Connecter | sans téléphone | Réseau | hors ligne |
| VPN | vide | Batterie | sans batterie |
| Énergie | repos | Général | repos |
| Accessibilité | repos | Apparence | repos, sélection |
| Bureau et Dock | repos, désactivé | Fenêtres | repos |
| Écrans | un écran, essai d'un réglage | Barre des menus | repos |
| Recherche | repos | Fond d'écran | repos, sélection, en ligne |
| Notifications | repos, vide | Son | sans sortie |
| Calme | repos, actif | Agenda | vide |
| Écran verrouillé | repos | Confidentialité et sécurité | repos |
| Empreinte et clé | sans lecteur | Utilisateurs | repos, modification |
| Clavier | repos, raccourcis | Souris | repos |
| Trackpad | sans trackpad | Imprimantes | vide |
| À propos | repos | Mises à jour | à jour, attente, erreur |
| Stockage | attente, repos | Date et heure | repos, désactivé |
| Sauvegardes | sans disque | Ouverture de session | repos, vide |
| Langue et région | repos | Apps par défaut | repos, attente |
| Polices | repos | Partage | désactivé |
| Zoom | repos, désactivé | Affichage (accessibilité) | repos |
| Mouvement | repos | Alertes | repos |
| Clavier (accessibilité) | repos | Lecteur d'écran | repos |
| Service de localisation | vide | Apps en arrière-plan | vide |
| Caméra | vide | Captures d'écran | vide |
| Changements de fond d'écran | vide | Bureau à distance | vide |
| Partage d'écran | vide | Agents | vide |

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
| VQ-050 | P2 | **Petits dessins de disposition : l'espace entre les zones disparaît.** Dans l'onglet d'un groupe, à l'échelle 1, « Deux colonnes » est un bloc plein et « Trois colonnes » n'en montre que deux. À droite, les blocs débordent sur le contour. | `ui/Grassfield/Ui/TileGlyph.qml` | Chaque zone commence et finit sur un pixel entier. L'espace fait au moins un pixel. | S C T | Corrigé (`e036cc24`) |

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
| VQ-046 | P2 | **Plateaux : sous le pointeur, la miniature devient un carré flou.** Le voile du survol passe sur la fenêtre, et Hyprland floute tout ce que cette surface dessine : on ne reconnaît plus la fenêtre au moment où on la vise. | `config/hypr/grassfield/windows.lua` (`gf-shell-blur`) | Un seuil entre le voile du survol et la Brume la plus claire : les plateaux restent flous, la miniature reste nette. | S C | Corrigé (`73f26e0e`) |
| VQ-047 | P3 | **Éditeur de dispositions : les plateaux se voient à travers une zone.** Leurs plaques et leurs noms, pâles, restent sous la zone de gauche. Les fenêtres, elles, sont cachées. | `shell/plateaus/Plateaus.qml`, `Tiers.js` | Les plateaux s'effacent tant que l'éditeur est ouvert sur leur écran. | S C | Corrigé (`1f8864b6`) |
| VQ-048 | P2 | **Miniature vivante : un halo de 12 px l'entoure** tant qu'elle est ouverte. Hyprland floute aussi son ombre : cette surface ne dit pas où s'arrête sa forme. | `config/hypr/grassfield/windows.lua` (`gf-shell-blur`) | La règle dont le seuil est au-dessus de l'ombre. Un test refuse toute surface sous l'autre règle qui ne donne pas sa forme. | S C | Corrigé (`d671bcc7`) |
| VQ-053 | P3 | **Deux écrans : Recherche est allumée sur les deux barres de menus.** Elle n'est ouverte que sur un écran, et les autres menus n'allument que la barre de leur écran. | `shell/menubar/MenuBar.qml`, `shell/shell.qml` | L'élément s'allume sur l'écran où Recherche est ouverte. | S C T | Corrigé (`a0b99850`) |
| VQ-054 | P2 | **Miniature vivante : l'écran se redessine sans arrêt, même quand rien ne bouge.** Hyprland recopie la fenêtre à chaque image de l'écran, pas à chaque changement. Chaque copie redessine la miniature, ce qui fait une image de plus, et ainsi de suite. Un test avec le vrai fichier compte 139 images en 3 secondes pour une fenêtre immobile. Sur un portable, la carte graphique ne se repose plus. | `shell/miniature/MiniaturePicture.qml` | La miniature demande ses images à son rythme (20 par seconde au plus), puis une par seconde au repos. | S T | Corrigé (`8f64a3fe`) |
| VQ-055 | P2 | **Fenêtres jointes : le pont de Brume se casse juste avant la jonction.** De loin il est beau, pincé au milieu. À moins de 20 px, la Brume coule le long des deux fenêtres, s'arrête coupée net en haut et en bas, et garde deux taches sombres. C'est l'image que l'on voit au moment de relâcher. | `compositor/src/core/Join.cpp` (`bridgeAt`), `DropProgram.cpp` | Deux formes fondent l'une dans l'autre jusqu'à 26 px : à moins, les fenêtres fondaient entre elles, sans le pont. La portée suit l'écart. | S C T | Corrigé (`a5452f70`) |
| VQ-056 | P3 | **Réglages rapides : « Batterie · Sur batterie ».** Sans durée estimée (juste après avoir débranché, par exemple), la ligne dit deux fois la même chose. | `shell/services/Battery.qml` (`description`) | L'état seul quand il dit déjà d'où vient le courant. | S C | Corrigé (`8d967764`) |
| VQ-058 | P2 | **Capture : Échap ne ferme plus après Tab.** Dès que le clavier est sur un bouton de la barre, Échap ne fait rien et l'écran reste couvert par la prise de vue. | `shell/capture/CaptureToolbar.qml` | Échap ferme Capture où que soit le clavier dans la barre ; un menu ouvert se ferme d'abord. | S C | Corrigé (`a7d79173`) |

### Apps

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-010 | P2 | **Fichiers, galerie : le panneau d'aperçu s'arrête avant ses boutons.** Ils sont sur une bande blanche, sans filet, sous un panneau vert pâle. | `apps/files/qml/PreviewPane.qml` (`actions`) | Le fond du panneau jusqu'en bas. | S | Corrigé (`4c08e9c7`) |
| VQ-011 | P3 | **« Afficher plus » pâlit avec la fenêtre** quand une autre est au premier plan, alors que le reste du contenu ne change pas : presque illisible. | `apps/files/qml/PreviewPane.qml:348` | `dimsWithWindow: false` : ce n'est pas un bouton de la barre d'outils. | S C | Corrigé (`4c08e9c7`) |
| VQ-012 | P3 | **Visionneuse : 12 px entre les groupes de sa barre d'outils et au bord**, 8 dans les autres apps. | `apps/preview/qml/Viewer.qml` | `window.itemsGap`. | M | Corrigé (`824727e4`) |
| VQ-013 | P3 | **Les barres latérales n'ont pas la même marge** : 18 px dans Réglages et Fichiers, 16 dans Mots de passe et Messages, 10 dans la Store. | `apps/store/qml/Sidebar.qml`, `apps/passwords/qml/Main.qml`, `apps/messages/qml/Main.qml` | Une seule marge, un seul jeton. | M | Corrigé (`ac2551cc`) |
| VQ-051 | P2 | **Messages : le dernier message est coupé à la première ouverture d'une conversation.** Il arrive seul, avec la date au-dessus ; quand les plus anciens le rejoignent, la date part et le message glisse de 26 px sous le champ de saisie. | `apps/messages/qml/Main.qml` | La liste reste sur le dernier message tant qu'on n'a pas remonté. | S T | Corrigé (`a06104ef`) |
| VQ-052 | P3 | **Store : une catégorie reste choisie pendant une recherche.** « Graphisme » est allumé à côté de « Résultats pour « imp » », alors que les résultats viennent de toute la Store (LibreOffice, Impression). | `apps/store/qml/Main.qml` (`search`) | Aucune ligne choisie sur la page des résultats, comme sur celle d'un type de document. | S C | Corrigé (`ba132f5d`) |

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
| VQ-044 | P3 | **Mot de passe : les points se touchent.** Dans tous les champs (connexion, verrouillage, demandes, Réglages), un pixel les sépare et le curseur colle au dernier. Au démarrage, aucun écart, et le premier point bute contre l'arrondi du champ. | `ui/Grassfield/Ui/PasswordField.qml`, `ui/Grassfield/Ui/Field.qml`, `packaging/plymouth/build.sh`, `ui/tokens/tokens.json` | Un écart commun entre les points (`control.passwordDotGap`), repris par le thème de démarrage. | S C | Corrigé (`064abb2b`) |
| VQ-045 | P2 | **Connexion : texte à franges orange et bleues.** La session et l'écran de verrouillage dessinent leur texte en gris (ADR-0003). L'écran de connexion n'a pas reçu ce réglage : ses lettres et ses points ont des bords colorés. | `packaging/greetd/greeter` | L'écran de connexion reçoit le même réglage que la session. | S M C | Corrigé (`a91b22e2`) |
| VQ-049 | P2 | **Question d'une clé d'accès : toujours sombre.** La fenêtre qui demande « Se connecter avec votre clé d'accès ? » ne lit aucun réglage : sombre sur un bureau clair, sans l'accent choisi, ni Augmenter le contraste, ni Réduire les animations, ni la taille du texte. | `apps/passkeys/window/main.cpp`, `apps/passkeys/qml/PasskeyAlert.qml` | Elle lit les réglages comme les autres fenêtres, avec le même code. | S C | Corrigé (`ad46e2cd`) |
| VQ-057 | P1 | **Champ de mot de passe muet au lecteur d'écran, et frappe épelée.** Le clavier est dans le champ, mais Orca n'en est pas averti : il reste sur le champ d'avant, n'annonce pas « Mot de passe », et dit à voix haute chaque lettre tapée. Le composant est celui du verrouillage, de la connexion, des autorisations, du trousseau et du Wi-Fi. | `ui/Grassfield/Ui/PasswordField.qml` | Le champ dit qu'il a le clavier ; son texte reste caché aux technologies d'assistance. Commit (R12). | S C | Corrigé (`e5fe1a57`) |

### Captures

Avant et après, recadrées, dans `docs/testing/shots/ui-audit-2027-01/` : VQ-001, 004, 006, 007, 008, 014, 022, 026 à 050, et 055 (après). Les autres
constats ont un test qui échouait avant la correction. `vu-surfaces.png`, `vu-mouvements.png` (Goutte, Pli, Pousse), `vu-mouvements-2.png`
(mot de passe faux, avancement, alerte, changement de bureau) et `vu-deux-ecrans.png` montrent ce que le premier passage n'avait pas ouvert.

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
- Des plantages de Hyprland sur le banc B : mon script remplaçait l'extension pendant que Hyprland s'en servait encore. Arrêté sans rien remplacer, il ne
  plante pas.
- Un écran resté noir une fois, rebranché pendant que les écrans étaient éteints. Pas revu en deux autres essais.
- Deux écrans verrouillés ont chacun leur champ. Le clavier suit le pointeur : s'il change d'écran après la frappe, Entrée agit sur le
  champ vide et rien ne se passe. Gênant, sans danger ; y toucher demande une relecture R12. À décider par le propriétaire.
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
| Goutte du volume | une seule image : elle part du bon symbole | `tst_motionroles` |
| Goutte, Pli et leur retour, Pousse depuis la Dock | sur le banc B, ralentis trente fois : pas de saut, de coin coupé ni de reste à la fin | `DropTest`, `SproutTest`, `FoldTest`, `MinimizeTest` |
| Pont entre deux fenêtres que l'on rapproche | sur le banc B, à six distances (**055**) | `DropProgramTest`, `JoinTest` |
| Changer de bureau | sur le banc B, ralenti : les fenêtres glissent, le fond, la barre et le Dock ne bougent pas | `tst_minimized` |
| Alerte du Dock | trois battements du fond, puis il reste ; l'icône ne bouge pas (état forcé : le banc A n'a pas Hyprland) | `tst_dockattention` |
| Avancement, mot de passe faux | ralentis douze fois : la ligne avance sans recul, le champ revient à sa place, et sous Réduire les animations il pâlit sans bouger | `tst_horizonprogress`, `tst_shakecue` |

À faire sur le portable : `just gate-frames --real`.

## Coût, comparé à `main`

Le shell de cette branche et celui de `main`, tour à tour sur le banc A, six fois chacun, jamais ensemble. Une série : Réglages rapides, menu Grassfield,
Recherche, Apps et luminosité, ouverts et fermés cinq fois. **Seul l'écart se lit** : le dessin est logiciel, les chiffres ne disent rien d'un vrai ordinateur
et ne remplacent pas les portes P1 à P5.

| Médiane (étendue) | `main` | Cette branche | Écart |
|---|---|---|---|
| Du lancement à l'usage (7 fois) | 2299 ms (2221 à 2317) | 2286 ms (2218 à 2317) | -0,6 % |
| Au repos, 30 s : images dessinées | 0 (0 à 0) | 0 (0 à 0) | = |
| Au repos, 30 s : processeur | 20 ms (20 à 30) | 25 ms (20 à 30) | le pas de la mesure est de 10 ms |
| Mémoire du shell, au repos | 447 Mo (425 à 469) | 459 Mo (435 à 471) | +2,7 % |
| Une série : processeur | 9300 ms (8330 à 9650) | 9190 ms (8200 à 9610) | -1,2 % |
| Une série : images dessinées | 1459 (1425 à 1517) | 1445 (1434 à 1527) | -1,0 % |
| Mémoire du shell, après la série | 576 Mo (564 à 591) | 564 Mo (556 à 593) | -1,9 % |

Aucun écart ne dépasse la dispersion d'un essai à l'autre : sur cette série, les 58 corrections ne coûtent ni ne rapportent rien. Au repos, il ne dessine rien, avant comme après.
VQ-054 (la miniature qui redessinait sans arrêt) n'est pas dans cette série : son test compte les images.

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
| Messages | = | = | **013** | = | = | = | = (**051**) | = |
| Store | = | = | **013** | fonds par catégorie (ADR-0107) | = | **052** | = | = |

### Ce que les autres publient, et ce que nous n'avions pas vérifié

Lu pour trouver nos oublis ; aucune de ces valeurs n'entre dans un jeton.

- **Un élément qui prend le focus n'est jamais caché par une barre** ([WCAG 2.2, 2.4.11](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html)) :
  Réglages fait défiler jusqu'à lui (`SettingsPage.qml`, `reveal`). Aucun test commun aux apps : à ajouter au contrôle A1.
- **Une infobulle se ferme sans bouger le pointeur et reste quand on la survole** ([WCAG 2.2, 1.4.13](https://www.w3.org/WAI/WCAG22/Understanding/content-on-hover-or-focus.html)) :
  les nôtres partent à un clic, pas à Échap. Idée pour après la 1.0 (Q-163), pas un constat.
- **Tout champ se remplit avec un clavier à l'écran, et chaque écran se lit sans le voir** ([GNOME, Accessibility](https://developer.gnome.org/hig/guidelines/accessibility.html)) :
  lu avec Orca depuis (**057**) ; le clavier à l'écran n'est pas vérifié ici.
- Contraste de 4,5:1 pour le texte et de 3:1 pour les symboles, cibles de 24 px : nos portes A2 et R-5.4.3 ont les seuils de WCAG 2.2 AA.
- Lus aussi, sans rien y trouver de plus à vérifier : [Android et Material](https://developer.android.com/design/ui/mobile/guides/foundations/accessibility),
  [Windows](https://learn.microsoft.com/windows/apps/design/accessibility/accessibility-overview), [Apple](https://developer.apple.com/design/human-interface-guidelines/accessibility.md).

## Non vérifié

Ce que les bancs ne peuvent pas dire : il faut le portable, un vrai téléphone ou une autre personne.

- **La fluidité, et le coût en valeur absolue** (P1, P2, P3, P5, le clic) : seulement comparé à `main`, plus haut.
- **Un vrai écran** : ses couleurs, sa luminosité, une fréquence variable ; deux vrais écrans.
- **Un vrai téléphone** : la radio, un vrai appel et son micro. Messages et Téléphone n'ont pas de son à eux : un message joue celui des notifications, la
  sonnerie reste sur le téléphone.
- **Le catalogue signé de Grassfield** dans la Store : seul celui d'Arch a été chargé.
- **Le démarrage et l'arrêt sur un vrai ordinateur** : vus dans la machine virtuelle, pas dans une image de démarrage.
- **Une personne qui se sert vraiment d'Orca** : ce qu'il dit a été lu, pas vécu.
- **La relecture R12** : VQ-002, 003, 027, 029, 034, 043, 044, 045, 049 et 057 touchent le verrou, la connexion ou un mot de passe. Personne d'autre ne les a relus.
- Les scripts `top_clamp.sh` et `window_edge.sh`, tels quels : leurs cas ont été refaits à la main sur le banc B et tiennent (le titre sous la barre, le
  redimensionnement, l'ombre et le bord mesurés des deux côtés). Les couches `nested` et `visual` n'ont pas été lancées en entier.
- `tst_authdialog.qml` ne se charge que dans Quickshell. `check-secrets` : les commits de la branche seulement, aucune fuite.

## Ce que le propriétaire doit regarder

1. **Les captures candidates** : `tests/visual/matrix.sh --scales "1 1.25"`, puis comparer `.dev/visual/matrix/` avec la version précédente. Surfaces
   touchées : Dock, menus Réseau et Son, Réglages rapides, Le Fil, menu du bureau, Vue d'ensemble, Réglages, Fichiers en galerie, barres latérales, champs
   de mot de passe, apps GTK.
2. **La fluidité**, sur secteur puis sur batterie : `just gate-frames --real`.
3. **Les fenêtres**, dans une session imbriquée (`just nested-up`) : `tests/compositor/top_clamp.sh`, puis `tests/compositor/window_edge.sh`.
4. **Le verrou, la connexion et une demande de mot de passe**, en clair et en sombre, puis un redémarrage : l'arc doit tourner sous la marque.
5. **Une décision.** Dans les alertes, le cadenas commence 15 px à droite du bord du texte : son cadre (64 px) est aligné, pas son dessin (48 px). C'est
   écrit ainsi au § 12.10. Le garder, ou aligner le dessin sur le texte ?

## Où on en est

**Tout ce que les deux bancs peuvent montrer a été regardé, et les 58 constats sont corrigés.** Un second passage a pris ce que le premier laissait « non
vérifié » : il a donné les constats 051 à 058, dont le seul P1. Il reste ce qui demande le portable, un vrai téléphone ou une autre personne. Par partie du mandat :

| Partie | Fait | Manque |
|---|---|---|
| 1. Inventaire | une ligne par surface, avec ses états, son banc et sa capture | des scénarios de capture : beaucoup de surfaces n'en ont pas |
| 2. Fondations | les contrôles ; la Brume à ses trois niveaux sur chaque fond | rien |
| 3. Composants | la galerie, cinq échelles, clair, sombre, contraste renforcé | rien |
| 4. Shell | la base et chaque variante, Dock à gauche et à droite, Dense, échelle 2 | rien |
| 5. Apps et Réglages | 52 pages en clair et en sombre, toutes les apps, un téléphone simulé, le catalogue d'Arch | un vrai téléphone, le catalogue signé |
| 6. Session et autres | arrêt, connexion, verrou, mots de passe, portail, mise à jour, GTK, Qt, Chromium, Firefox | rien |
| 7. Mouvement | au ralenti, image par image, et sous Réduire les animations | la cadence |
| 8. Entre les surfaces | le tableau des apps, les sources publiques, le coût comparé à `main` | le coût, sur une vraie machine |
| 9. Corriger | 58 constats sur 58 | rien |
| 10. Clore | ce document, § 16.3, la liste du propriétaire | la relecture R12, les captures approuvées |

La pull request reste en brouillon.

Reprendre par : la liste du propriétaire ci-dessus, puis la relecture R12.
