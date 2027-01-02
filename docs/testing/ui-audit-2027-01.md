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

75 constats : 0 P0, 1 P1, 37 P2, 37 P3.

Sur les 234 cases du tableau qui s'appliquent, **92 % sont vérifiées** (216), et **61 % de celles-là étaient tenues**
(132) avant correction. 7 ne le sont que par des tests : les sons, que personne n'a écoutés ici. Aucune surface n'est déclarée finie : il y manque
les étapes 3 et 4 du § 16.2, et la colonne Performance demande un vrai ordinateur.

`S`, `T` : tenu, avec sa preuve. Un **numéro** : un écart, le constat VQ du même numéro. `?` : non vérifié. `·` : sans objet.

| Surface | Géométrie | Typographie | Couleur | Matière | Symboles | Composants | Mouvement | Interaction | Mots | Disposition | Performance | Session | Apps tierces | Son |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Barre des menus et ses menus | S T | S T | S T | S T | S T | **007** | **073** | **053** | **024, 036** | S T | ? | S | · | · |
| Dock, ses menus, ses dossiers | S T | S T | **039** | **063** | **001** | **007** | S T | S T | S T | S T | ? | S | · | T |
| Bureau et widgets | S T | S T | S T | **026** | S T | S T | **065** | S T | S T | **071** | ? | S | · | · |
| Réglages rapides, menus Réseau et Son | **008** | S T | S T | **063** | S T | **006** | S T | **068** | **024, 038, 056** | **009** | ? | · | · | T |
| Le Fil et bannières | S T | **005** | S T | **004, 034** | S T | **033** | **066, 070** | **075** | S T | **005, 035** | ? | · | · | T |
| Recherche | **030** | S T | S T | S T | **001** | S T | S T | **075** | S T | S T | ? | · | · | · |
| Apps (le lanceur) | S T | S T | S T | S T | **001** | S T | S T | **075** | S T | S T | ? | · | · | · |
| Vue d'ensemble, Plateaux, sélecteur | S T | S T | **028** | **034, 046, 047** | S T | S T | S T | S T | S T | S T | ? | · | · | · |
| Volume, capture, alertes, aide, miniature | S T | S T | S T | **002, 048, 063** | S T | **037** | S T | **058, 074, 075** | S T | **059** | **054** | · | · | T |
| José | S T | S T | S T | S T | S T | S T | **069** | **074** | S T | S T | ? | · | · | · |
| Réglages | **017, 020, 021, 031** | S T | **015, 016** | · | **019** | **022, 023** | S T | **074** | **014, 018, 024** | S T | ? | · | · | T |
| Fichiers | **013** | S T | **010, 011** | · | S T | **027** | S T | **074, 075** | S T | S T | ? | · | · | T |
| Terminal | S T | S T | S T | · | **001** | **027** | S T | **067, 074** | S T | S T | ? | · | · | · |
| Visionneuse, Activité, Mémos, Captures | **012** | S T | S T | S T | S T | **027** | S T | **074, 075** | S T | S T | **062** | · | · | · |
| Mots de passe | **013** | S T | **003** | · | **001** | S T | S T | **074** | S T | S T | ? | · | · | · |
| Messages, Téléphone, Agenda | **013** | S T | S T | · | **001** | S T | **072** | **075** | S T | **051** | ? | · | · | T |
| Store | **013** | S T | S T | · | S T | S T | S T | **052, 074, 075** | S T | S T | ? | · | · | · |
| Fenêtres : titre, capsule, ombre, bord, dispositions | S T | S T | S T | **055, 063** | **050** | S T | S T | **064** | S T | **032, 042** | ? | · | S T | · |
| Démarrage, connexion, verrou, mots de passe demandés | **044** | **045** | **049** | **034, 063** | S T | **003** | **043** | **057, 060** | **029** | **059** | ? | **061** | · | · |
| Portail : fichiers, impression, choix d'une app, autorisations | S T | S T | S T | S T | S T | S T | S T | **074** | **040** | **059** | ? | · | S T | · |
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
qui la prend ; après « — », ce qu'il faudrait pour la prendre : elle a été regardée à la main. Les mouvements sont plus bas, les composants dans la galerie (`tests/visual/components.sh`).

**Barre des menus et panneaux**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Barre des menus | repos, survol, ouvert, fond clair, sombre ou chargé, sous une fenêtre, trop étroite | A B | `menubar` |
| Menu Grassfield | repos, survol, sélection au clavier, désactivé | A B | `systemmenu` |
| Menu de l'app, et ses menus Fichier et Fenêtre | repos, survol, sélection au clavier, désactivé, sans app | A B | `appmenu` |
| Menus publiés par une app | repos, survol, sélection au clavier, désactivé | A (vide) | `flow-lib` |
| Menu d'un élément d'état | repos, survol, sélection au clavier, désactivé | A (vide) | `menubar-status` |
| Menu « … » des éléments cachés | repos, survol, sélection au clavier, désactivé | A | — une barre trop étroite |
| Réglages rapides | repos, survol, actif, désactivé, détail, attente | A B | `controlcenter`, `controlcenter-detail`, `controlcenter-reopen` |
| Son | repos, muet, sans sortie | A B | `panels` |
| Réseau | repos, survol, sélection au clavier, désactivé, hors ligne, attente | A B | `panels` |
| Batterie | repos, survol, sélection au clavier, désactivé, charge, faible, critique | A | — une batterie |
| Lecture en cours | repos, pause, sans pochette | A | — un lecteur |
| Clavier | repos, survol, sélection au clavier, désactivé | A | `flow-inputsource` |
| Rester éveillé | repos, survol, sélection au clavier, désactivé, actif | A | — son heure de fin change |
| Horloges | repos, vide | A | — l'heure qu'elles disent change à chaque passage |
| État du système | repos | A | — ses chiffres changent |
| Usage des agents | repos, vide | A | — un abonnement |
| Partage d'écran en cours | repos, survol, sélection au clavier, désactivé | A | — un partage |
| Micro ou caméra en service | repos, survol, sélection au clavier, désactivé | A | — un micro en service |
| En cours (capsule et panneau) | avance, fin, erreur, plusieurs | A | `ongoing-capsule` |
| José, et José à côté | accueil, attente, réponse, erreur, sans modèle | A B (accueil) | `panels` |

**Dock, bureau et fenêtres**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Dock, ligne d'horizon | repos, survol, appui, ouvert, lancement, attention, glisser, caché | A B | `dock` |
| Dock, étagère, et à gauche ou à droite | les mêmes | A B | `dock-macos` |
| Menu d'un élément du Dock | repos, survol, sélection au clavier, désactivé | A B | `panels` |
| Dossier du Dock | repos, survol, vide | A B | `dock-stacks` |
| Infobulle du Dock | visible | A B | `dock` |
| Bureau et ses icônes | repos, survol, sélection, renommer, glisser | A B | `menubar` |
| Menu du bureau | repos, survol, sélection au clavier, désactivé | A B | `desktop-menus` |
| Widgets du bureau | repos, modification, vide, hors ligne | A | `desktop`, `widgets-blur` |
| Fond d'écran | jour, soir, nuit, couleur, image, vidéo, en ligne | A B | `wallpaper` |
| Titre, capsule, bord et ombre d'une fenêtre | active, inactive, survol, appui, agrandie | B | `titlebar` |
| Choix d'une place au survol du bouton | repos, survol, désactivé | A | `panels` |
| Proposition pour la place libre | repos, survol | A | — un geste |
| Vue d'ensemble | repos, survol, sélection, glisser, vide | A B | `overview`, `overview-desktops` |
| Plateaux | repos, survol, couverts par une fenêtre | B | `plateaus` |
| Sélecteur d'apps | repos, sélection, une seule app | B | `switcher` |
| Mise en Place, et l'enregistrer | repos, vide, erreur | A | `panels` |
| Éditeur de dispositions | repos, désactivé | B | `covers` |
| Bande de dispositions, pendant un glisser | repos, zone visée | B | — un geste |
| Onglet de fenêtres réunies | repos, choix d'une disposition | B | — un geste |
| Miniature vivante | repos, survol | B | — un geste |
| Choisir une partie d'une fenêtre | zone | B | — un geste |
| Marques du pointeur (clic, le retrouver) | visible | B | — un mouvement |
| Écran de veille | image | A | `covers` |
| Curseurs | flèche, main, texte, attente, redimensionner | B (flèche, main, texte) | — aucune surface |

**Recherche, Apps, notifications**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Recherche | vide, résultats, sélection, aucun résultat, attente | A B | `search` |
| Apps | repos, survol, sélection, recherche, aucun résultat | A B | `apps` |
| Le Fil | repos, vide, groupe, Calme | A B | `notificationcenter` |
| Bannière | repos, survol, actions, réponse, pile | A B | `notificationcenter` |
| Volume, luminosité, clavier | niveau, muet | A B | `osd-inputsource` |
| Capture : la barre | repos, sélection, zone, compte à rebours | A | `desktop`, `capture-suite` |
| Capture : la vignette | repos | B | `capture-suite` |
| Capture : dessiner sur l'écran | repos, désactivé | A | `capture-suite` |
| Capture : l'écran figé | zone, loupe | B | `capture-suite` |
| Éclair du bord de l'écran (alerte) | visible | B | — un mouvement |
| Emoji et caractères | repos, recherche, sélection, vide | A | `panels` |

**Dialogues du shell**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Éteindre, redémarrer, veille | repos, focus, bouton par défaut | A | `panels` |
| Confirmer, avec ou sans compte à rebours | repos, focus, bouton par défaut, destructif | A | `panels` |
| Avis | repos, focus, bouton par défaut | A | `degraded-notice` |
| À propos d'une app | repos, focus, bouton par défaut | A | `panels` |
| Arrêter une app | repos, sélection, ne répond pas | A B | `panels` |
| Raccourcis clavier | repos, recherche | A | `panels` |
| Aide | repos, page | A | `panels` |
| Reprendre la session | liste, sans document | A | — une session à reprendre |
| Écran sans fil | recherche, aucun écran, erreur | A | `panels` |
| Demande d'un agent | repos, focus, bouton par défaut | A | — un programme qui demande |
| Téléphone utilisé comme caméra | attente, relié, arrêté, erreur | A B (attente) | — son code change à chaque passage |
| Choix de l'écran à partager | repos, sélection, vide | A | — un programme qui demande |
| Quoi de neuf | repos | A | — son texte change à chaque version |

**Session**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Démarrage et arrêt (Plymouth) | attente, demande du mot de passe du disque | B | — hors de la session |
| Connexion | repos, frappe, vérification, mot de passe faux, plusieurs comptes | A B | — hors de la session |
| Verrou | repos, frappe, vérification, mot de passe faux, bloqué | B | `lock` |
| Demande de mot de passe (système) | repos, frappe, vérification, faux, détails | A B | — un programme qui demande (R12) |
| Demande de mot de passe (trousseau, Git, SSH) | repos, frappe, nouveau mot de passe, faux | A B | — un programme qui demande (R12) |
| Écran de sortie | attente | A | `covers` |
| Mode sans échec | repos | A | `safe-mode` |
| Assombrir avant la veille | visible | B | — un mouvement |

**Portail et apps tierces**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Ouvrir et enregistrer un fichier | repos, sélection, vide, remplacer | A | `portal` |
| Imprimer | repos, sans imprimante | A | `portal` |
| Choisir une app | repos, sélection, vide | A | `portal` |
| Autorisation (caméra, position, fond, capture) | repos, focus, bouton par défaut | A | `portal` |
| Clé d'accès : la question | repos, plusieurs comptes | A | `portal` |
| Une app GTK 4 | repos, sombre | B | — l'app d'un autre |
| Une app GTK 3 | repos, sombre | B | — l'app d'un autre |
| Une app Qt | repos, sombre | B | — l'app d'un autre |
| Chromium et Firefox | repos, sombre, plein écran | B | — l'app d'un autre |

**Apps**

| Surface | États | Banc | Capture |
|---|---|---|---|
| Fichiers | icônes, liste, colonnes, galerie, sélection, vide, attente, erreur, inactive | A B | `files` |
| Visionneuse, Coup d'œil | image, texte, PDF, sans aperçu | A | `flow-preview` |
| Mémos | repos, vide, replié, translucide | A B | `windows` |
| Messages | sans téléphone, conversations, premier message, hors de portée | A | `windows` |
| Téléphone | sans téléphone, appel reçu, en cours, clavier, journal | A | `windows` |
| Mots de passe | verrouillé, liste, sélection, modification, vide | A | `windows` |
| Activité | liste, sélection, graphiques, inactive | A | — ses chiffres changent |
| Store | accueil, catégorie, fiche, recherche, sans catalogue | A | `windows` |
| Terminal | repos, onglets, sélection, recherche, inactive | A B | `windows` |
| Captures : l'éditeur | repos, annotation, rogner | A | `windows` |
| Agenda | jour, semaine, mois, vide | A | `notificationcenter` |
| À propos de Grassfield | repos | A | `windows` |

**Réglages** : tous vus sur le banc A, en clair et en sombre. Captures : `settings` (Apparence), et toutes avec `settings-pages`.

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
| VQ-059 | P3 | **Alertes : le symbole n'est pas aligné sur le texte.** Centré dans un cadre de 64 px, il commence 12 à 15 px à droite du titre, du message et des boutons qui sont dessous. C'était écrit ainsi au § 12.10. | `shell/overlay/Dialog.qml`, `shell/whatsnew/WhatsNewPanel.qml`, `apps/files/qml/AccessAlert.qml`, puis `AuthDialog.qml`, `SecretSheet.qml`, `SafeModeCard.qml` | Un seul composant, `AlertSymbol` : le dessin commence sur la ligne du titre. Le § 12.10 le dit. Deux commits, dont un (R12). | S C T | Corrigé (`95b6ad54`, `3694271c`, `6f0ff101`) |
| VQ-064 | P2 | **Une fenêtre qui s'ouvre prend un pointeur qui est ailleurs.** Ouverte au clavier, elle le croit chez elle tant qu'il ne bouge pas : dans Réglages, une ligne reste allumée sans raison, et un clic sur le bureau part dans la fenêtre. Hyprland cherche ce qui est sous le pointeur alors que la fenêtre est encore en haut à gauche de l'écran, avant d'être à sa place, et ne cherche plus ensuite. | `compositor/src/LayerPointer.cpp` | L'extension fait chercher encore une fois quand la fenêtre est à sa place. Le clavier ne bouge pas. Hyprland 0.57 seulement : la 0.56 n'a pas de quoi le faire sans toucher au clavier. | S C T | Corrigé (`d88ef535`) |
| VQ-074 | P2 | **Au clavier, la page ne suit pas.** Tab va à un contrôle sous le bord, et la vue reste où elle est : on ne voit plus où est le clavier. Dans les feuilles, Réglages, les détails de Mots de passe, les réglages de la Store et du Terminal, l'Aide, José, l'aperçu de Fichiers, la liste des raccourcis. | `ui/Grassfield/Ui/Sheet.qml`, `apps/settings/qml/SettingsPage.qml`, `apps/passwords/qml/DetailPane.qml`, `shell/overlay/HelpPanel.qml`… | Une seule pièce partagée, `FocusInView` ; un contrôle la demande à toute vue qui défile. | C T | Corrigé (`fd29bccd`) |
| VQ-075 | P2 | **L'anneau du clavier est coupé par la vue qui le porte.** De 2 à 5 px manquent, en haut, en bas ou sur les côtés : cartes et widgets du Fil, filtres de Recherche et d'Apps, premier et dernier sujets de l'Aide, conversation de Messages, chemin et dernière colonne de Fichiers, Performance et « Autres programmes » d'Activité, histoire de la Store. | `shell/notifications/Feed.qml`, `shell/search/SearchPanel.qml`, `apps/files/qml/PathBar.qml`, `apps/messages/qml/Main.qml`, `apps/store/qml/CardShelf.qml`… | Chaque vue laisse à l'anneau sa place : `PixelGrid.ringRoom`. | S C T | Corrigé (`1c60035c`, `c83e404d`) |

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
| VQ-063 | P2 | **Réglages rapides : plus de flou à partir de la deuxième ouverture**, avec Réduire les animations. Les icônes du bureau se lisent à travers le panneau. Le flou est bien demandé, mais au bord gauche de l'écran : Quickshell ne relit la place d'une surface que si elle bouge elle-même, pas si ce qui la porte bouge ou si elle grandit. Même cause, en plus discret : le voile du Dock quand les icônes glissent, et trois alertes pendant leur entrée (Nouveautés, éditeur de dispositions, mode sans échec). | `shell/overlay/Overlay.qml`, `shell/dock/Dock.qml`, `shell/whatsnew/`, `shell/layouts/`, `ui/Grassfield/Ui/AlertFrame.qml`, puis `shell/security/safemode/` | La place du flou est donnée en nombres, à partir de ce qui est vraiment dessiné. Un test compare les deux. Deux commits, dont un (R12). | S C T | Corrigé (`2f694942`, `9d62dd77`) |
| VQ-065 | P3 | **Widget tiré sur le bureau : il passe sous les autres.** Chaque widget est une surface, et la dernière posée est au-dessus. Celui que l'on tient disparaît donc derrière ceux qui ont été ajoutés après lui. | `shell/desktop/DesktopWidgets.qml` | Tant qu'on le tient, il est au-dessus de tout, fenêtres comprises. | S C T | Corrigé (`19a837ee`) |
| VQ-066 | P3 | **Le Fil : effacer une alerte fait sauter le reste.** La carte effacée disparaît d'un coup, les widgets sautent à leur nouvelle place pendant que les cartes y glissent, et le bouton passe par-dessus eux. | `shell/notifications/NotificationList.qml`, `Feed.qml` | La carte sort en s'effaçant, et tout ce qui est dessous monte ensemble. | S C T | Corrigé (`53501f5e`) |
| VQ-068 | P2 | **Connecter : la liste change d'ordre sous le clavier.** Quand un appareil arrive ou part, la ligne choisie n'est plus la même, et Entrée en ouvre une autre. La liste devait attendre que le clavier en sorte ; elle ne savait pas qu'il y était. | `shell/overlay/controlcenter/ConnectList.qml` | L'ordre ne change plus tant que le clavier est dans la liste. | C T | Corrigé (`dd2fd30c`) |
| VQ-069 | P3 | **José : l'accueil s'efface par-dessus la réponse.** À la première question, « Bonjour », le portrait et les idées restent 120 ms sur la conversation déjà affichée : texte sur texte. | `shell/jose/JosePanel.qml` | L'accueil part d'abord, la conversation vient ensuite, dans le même temps. | S C T | Corrigé (`4ab8e542`) |
| VQ-070 | P3 | **Le Fil : arrêter un minuteur fait sauter les cartes.** Sa ligne disparaît, les cartes et les widgets montent d'un coup, et le bouton les rejoint après. | `shell/notifications/Feed.qml`, `PlaceGlide.qml` | Toute la colonne glisse ensemble. | S C T | Corrigé (`c586dbb2`) |
| VQ-071 | P3 | **Galerie de widgets : la liste est coupée 34 px au-dessus du bord.** La rangée qui continue s'arrête net, sur une bande vide gardée pour un message qui n'est pas là. | `shell/widgets/WidgetGallery.qml` | La liste va jusqu'au bord, et laisse sa place au message quand il y en a un. | S C T | Corrigé (`66ed2e01`) |
| VQ-073 | P3 | **Répondre à un appel : la capsule saute de 130 px avant de se replier, et le numéro perd sa fin.** Elle suit son élément dans la barre, qui s'élargit au même moment. | `shell/menubar/OngoingCapsule.qml` | Elle se replie de là où elle est, et ses mots restent entiers. | S C T | Corrigé (`44375a28`) |

### Apps

| N° | Niveau | Constat | Où | Correction | Vu | État |
|---|---|---|---|---|---|---|
| VQ-010 | P2 | **Fichiers, galerie : le panneau d'aperçu s'arrête avant ses boutons.** Ils sont sur une bande blanche, sans filet, sous un panneau vert pâle. | `apps/files/qml/PreviewPane.qml` (`actions`) | Le fond du panneau jusqu'en bas. | S | Corrigé (`4c08e9c7`) |
| VQ-011 | P3 | **« Afficher plus » pâlit avec la fenêtre** quand une autre est au premier plan, alors que le reste du contenu ne change pas : presque illisible. | `apps/files/qml/PreviewPane.qml:348` | `dimsWithWindow: false` : ce n'est pas un bouton de la barre d'outils. | S C | Corrigé (`4c08e9c7`) |
| VQ-012 | P3 | **Visionneuse : 12 px entre les groupes de sa barre d'outils et au bord**, 8 dans les autres apps. | `apps/preview/qml/Viewer.qml` | `window.itemsGap`. | M | Corrigé (`824727e4`) |
| VQ-013 | P3 | **Les barres latérales n'ont pas la même marge** : 18 px dans Réglages et Fichiers, 16 dans Mots de passe et Messages, 10 dans la Store. | `apps/store/qml/Sidebar.qml`, `apps/passwords/qml/Main.qml`, `apps/messages/qml/Main.qml` | Une seule marge, un seul jeton. | M | Corrigé (`ac2551cc`) |
| VQ-051 | P2 | **Messages : le dernier message est coupé à la première ouverture d'une conversation.** Il arrive seul, avec la date au-dessus ; quand les plus anciens le rejoignent, la date part et le message glisse de 26 px sous le champ de saisie. | `apps/messages/qml/Main.qml` | La liste reste sur le dernier message tant qu'on n'a pas remonté. | S T | Corrigé (`a06104ef`) |
| VQ-052 | P3 | **Store : une catégorie reste choisie pendant une recherche.** « Graphisme » est allumé à côté de « Résultats pour « imp » », alors que les résultats viennent de toute la Store (LibreOffice, Impression). | `apps/store/qml/Main.qml` (`search`) | Aucune ligne choisie sur la page des résultats, comme sur celle d'un type de document. | S C | Corrigé (`ba132f5d`) |
| VQ-062 | P3 | **Mémo opaque : Hyprland floute pour rien ce qu'il y a derrière.** On n'en voit rien, et cela se refait à chaque clignotement du curseur : 4,0 s de processeur par image au lieu de 2,7 s, sur la machine virtuelle sans carte graphique. | `config/hypr/grassfield/windows.lua` (`gf-memos-blur`), `apps/memos/qml/MemoWindow.qml` | Le mémo dit à Hyprland quand il est translucide, et la règle ne vaut qu'alors. | S T | Corrigé (`5b158b81`) |
| VQ-067 | P2 | **Terminal : fermer un volet laisse le clavier nulle part.** Le volet voisin a l'air actif, mais ce que l'on tape est perdu jusqu'à un clic. | `apps/terminal/qml/TerminalTab.qml` | Le volet qui reste prend le clavier. | S C T | Corrigé (`0550fa85`) |
| VQ-072 | P3 | **Messages : le dernier message est coupé pendant une image.** Quand les anciens messages arrivent, la conversation revient à sa fin une image trop tard. | `apps/messages/qml/Main.qml` | Elle y revient dans la même image. | S C T | Corrigé (`67dadd19`) |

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
| VQ-060 | P2 | **Deux écrans verrouillés : un mot de passe tapé à cheval est refusé.** Chaque écran a son champ, et le clavier va à l'écran où est le pointeur. Commencé sur l'un et fini sur l'autre, le mot de passe part coupé en deux ; Entrée sur le champ vide ne fait rien. | `shell/security/lock/LockView.qml`, `Lock.qml`, `ui/Grassfield/Ui/PasswordField.qml` | Ce qui est tapé suit le clavier, d'un champ à l'autre, et un seul champ le garde. Vu sur Hyprland : une moitié sur chaque écran, une seule Entrée, la session s'ouvre. Commit (R12). | S C T | Corrigé (`8a91df6e`, `c267e29b`) |
| VQ-061 | P2 | **Écrans éteints au redémarrage du verrou : le premier ordre de les allumer est refusé.** Juste après son lancement, le service de sécurité ne sait pas encore que Hyprland parle Lua et envoie `dpms on` dans l'ancienne syntaxe. Le verrou attend l'essai suivant, deux secondes plus tard. | `shell/security/idle/Idle.qml` (`setDisplays`) | L'ordre part toujours en Lua, la seule configuration de Grassfield. Commit (R12). | S T | Corrigé (`d6dc10fb`) |

### Captures

Avant et après, recadrées, dans `docs/testing/shots/ui-audit-2027-01/` : VQ-001, 004, 006, 007, 008, 014, 022, 026 à 050, 059, 063, 064, 066, 071, 075, et 055 (après). Les autres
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
- Trouvé en passant, hors du visuel, et corrigé : `tests/ci/connect_off.py` échouait sur `main` et rien ne le lançait, pas plus que trois autres tests
  statiques. `just check-shell` les lance. Un mutant de `tests/security/mutate_authdialog.sh` ne trouvait plus son texte : il le retrouve (R12).
- Les dossiers bleus : le thème d'icônes de la décision Q-154.
- Un mémo ouvert occupe Hyprland sur le banc B tant que son curseur clignote, même sans flou : 2,6 à 2,8 s de processeur par image, sans carte
  graphique, prennent tout le temps qu'il y a. C'est le banc. Le flou inutile, lui, était un écart : VQ-062.
- Des plantages de Hyprland sur le banc B : mon script remplaçait l'extension pendant que Hyprland s'en servait encore. Arrêté sans rien remplacer, il ne
  plante pas.
- Un écran resté noir une fois après l'avoir rebranché : le verrou éteint les écrans après 30 s sans frappe, et la capture est tombée 11 s après. Le journal
  le dit ; ils se rallument à la première touche. En le cherchant, un autre écart a été trouvé et corrigé : VQ-061.
- `tests/compositor/top_clamp.sh` et `window_edge.sh`, lancés tels quels pour la première fois, échouaient sur le banc B. Les fenêtres étaient justes ; les scripts
  non, et ils sont corrigés. L'un coupait le geste du pointeur à 30 s, l'autre mesurait le bord sur une image de Réglages et sur la capsule du titre.
- Une ligne verte d'un pixel aux coins d'une fenêtre exclue des captures, dans une image prise par Hyprland : c'est son masque, et rien ne s'y lit.
- Un voile resté sur une icône du Dock après le départ du pointeur : le pointeur du banc A disparaît sans le dire. Rien de tel avec celui du banc B.
- La capsule « En cours » semblait loin de son élément sur une capture : la barre venait de changer. Tenue deux minutes, elle pend exactement dessous.
- Un texte plus long que son champ : il est coupé au bord du champ et suit le curseur, partout.
- Les rangées de Fichiers, d'Activité et des vignettes de la Visionneuse n'ont pas d'anneau : la sélection dit où l'on est (§ 12.9).
- Trouvé en passant, et corrigé : `scripts/dev/shell-run.sh` gardait le processus de sécurité d'avant quand on relançait le shell pour un lecteur d'écran, et
  le champ du verrou restait introuvable ; la formule du jour de José suivait la vraie heure sur un banc où l'heure est arrêtée ; la capture `exit-cover` était celle de l'économiseur.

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
| Le Fil : effacer une alerte, un minuteur qui part | ce qui part et ce qui prend sa place bougent ensemble (**066**, **070**) | `feed_motion.sh` |
| José : de l'accueil à la conversation | l'un, puis l'autre (**069**) | `jose_panel` |
| Appel reçu, répondu, manqué, et son clavier | la capsule s'ouvre et se replie sur place (**073**) | `menubar_call.sh` |
| Widget tiré et posé | au-dessus des autres, puis à sa place (**065**), sur le banc B aussi | `tst_widgets` |
| Messages : ouvrir, changer de conversation, envoyer | la fin de la conversation tient dans chaque image (**072**) | `tst_messages` |
| Terminal, Mots de passe, Mémos, Store, impression, choix d'une app | un volet fermé rend le clavier (**067**) ; rien d'autre à redire | les tests de chaque app |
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

Aucun écart ne dépasse la dispersion d'un essai à l'autre : sur cette série, les corrections 001 à 058 ne coûtent ni ne rapportent rien. Au repos, il ne dessine rien, avant comme après.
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
  plusieurs vues ne suivaient pas le clavier, et d'autres coupaient son anneau. Corrigé partout (**074**, **075**), et tenu par un contrôle commun :
  `tests/ci/focus_in_view.py` demande à chaque vue qui défile de suivre, ou de dire pourquoi elle ne le fait pas.
- **Une infobulle se ferme sans bouger le pointeur et reste quand on la survole** ([WCAG 2.2, 1.4.13](https://www.w3.org/WAI/WCAG22/Understanding/content-on-hover-or-focus.html)) :
  les nôtres partent à un clic et dès que le pointeur sort. Laissé ainsi : Échap fermerait l'infobulle avant le panneau, et il faudrait deux appuis pour fermer
  tout panneau où le pointeur repose sur un bouton. Ni le cahier (R-8.5) ni le système de design (Q-56) ne demandent autre chose.
- **Tout champ se remplit avec un clavier à l'écran, et chaque écran se lit sans le voir** ([GNOME, Accessibility](https://developer.gnome.org/hig/guidelines/accessibility.html)) :
  lu avec Orca depuis (**057**). Le clavier à l'écran est celui d'Omarchy (squeekboard), pas une surface de Grassfield : il n'est sur aucun des deux bancs.
- Contraste de 4,5:1 pour le texte et de 3:1 pour les symboles, cibles de 24 px : nos portes A2 et R-5.4.3 ont les seuils de WCAG 2.2 AA.
- Lus aussi, sans rien y trouver de plus à vérifier : [Android et Material](https://developer.android.com/design/ui/mobile/guides/foundations/accessibility),
  [Windows](https://learn.microsoft.com/windows/apps/design/accessibility/accessibility-overview), [Apple](https://developer.apple.com/design/human-interface-guidelines/accessibility.md).

## Scripts qui demandent une session

Le 2 janvier, lancés tels quels dans la machine virtuelle, où la session du dépôt prend une console à elle seule (`docs/testing/vm-bench.md`) :

| Script | Résultat |
|---|---|
| `compositor/top_clamp.sh` | tout passe, Chromium compris |
| `compositor/window_edge.sh` | 149 vérifications, tout passe (evince n'y est pas installé) |
| `security/notif_remote_image.sh`, `safe_mode_nested.sh` | 4 et 31 vérifications, tout passe |
| `security/sheets_process.sh` | 18 vérifications, tout passe |
| `security/lock_keyboard_replaced.sh` | 9 vérifications, tout passe, chaque clavier étant là 6 s avant sa touche ; 0,15 s, le délai d'origine, ne se juge pas ici |
| `security/lock_privacy.sh` | tout passe : rien de privé sur l'écran verrouillé, ni en partage d'écran |
| `security/reload_locked.sh` | 93 vérifications passent, et rien n'atteint les fenêtres derrière le verrou. 4 échouent : des durées (200 ms, 1,5 s, 30 s) et une part de processeur, que ce banc ne peut pas juger |
| `compositor/layer_pointer.sh` | tout passe avec l'extension corrigée ; avec celle d'avant, `map-window` et `map-desktop` échouent (VQ-064). `LP_SLOW=8` ici |
| `visual/matrix.sh` | en sombre, échelle 1, transparence normale, en anglais et en français : 24 captures, regardées une à une ; elles ont donné VQ-063 et VQ-064. Ce n'est pas une comparaison : elle se fait sur l'ordinateur du propriétaire |

Leurs délais étaient faits pour un ordinateur qui dessine : ils se règlent maintenant. Deux vérifications étaient trop faibles, et sont plus strictes : une fuite dont
une lettre se répète (« uuicrash ») échappait à `reload_locked.sh`, et `sheets_process.sh` prenait un appel coupé pour une réponse.

## Relecture R12

Faite le 2 janvier 2027 par un agent qui n'est pas l'auteur, pas par une personne (même règle que Q-187). Il a lu VQ-002, 003, 027, 029, 034, 043, 044, 045,
049, 057, 059, 060, 061, 063 (mode sans échec) et 075 (`AuthDialog.qml`, `LockView.qml` : du dessin, rien d'autre), le mutant de `mutate_authdialog.sh`, puis les scripts de sécurité que l'audit a changés.

- **Rien ne déverrouille, n'envoie ni n'autorise sans un geste de la personne, et aucun mot de passe ne va ailleurs qu'avant.**
- VQ-060 avait trois défauts, corrigés et relus une seconde fois : `tests/ci/greeter_ui.py` refusait la seconde lecture du champ ; la touche qui réveille les écrans
  n'était retenue que par un écran, et une espace pouvait manquer au mot de passe ; si « Changer d'utilisateur » avait le focus sur l'autre écran, Entrée
  était à lui.
- Dans les scripts, des contrôles que j'avais assouplis pour un banc lent laissaient passer le défaut qu'ils cherchent. Chacun a été resserré, puis relu. L'étape
  `display-off` de `lock_privacy.sh` l'a été cinq fois : elle pouvait encore passer si l'écran s'était rallumé pour une autre raison que la sortie de veille,
  ou s'il était déjà éteint. Elle exige maintenant la durée, la cause écrite au journal et l'état donné par Hyprland. Elle regarde aussi la
  première image après chaque réveil : rien de privé, pas même un instant.
- `LockStill.qml` et une partie de `LockView.qml` viennent de la fusion de `main` (pull request 325, le fond en images), qui a sa propre section R12 : il ne les a pas lus.
- Il n'a pas pu voir : une touche morte en attente au moment de passer d'un écran à l'autre, et un rechargement du shell pendant que deux écrans sont verrouillés.

## Non vérifié

Ce que les bancs ne peuvent pas dire : il faut le portable, un vrai téléphone ou une autre personne.

- **La fluidité, et le coût en valeur absolue** (P1, P2, P3, P5, le clic) : seulement comparé à `main`, plus haut.
- **Un vrai écran** : ses couleurs, sa luminosité, une fréquence variable ; deux vrais écrans.
- **Un vrai téléphone** : la radio, un vrai appel et son micro. Messages et Téléphone n'ont pas de son à eux : un message joue celui des notifications, la
  sonnerie reste sur le téléphone.
- **Le catalogue signé de Grassfield** dans la Store : seul celui d'Arch a été chargé.
- **Le démarrage et l'arrêt sur un vrai ordinateur** : vus dans la machine virtuelle, pas dans une image de démarrage.
- **Une personne qui se sert vraiment d'Orca** : ce qu'il dit a été lu, pas vécu.
- **Une relecture R12 par une personne** : elle a été faite par un agent qui n'a pas écrit ce code, en plusieurs passes (plus bas, « Relecture R12 »).
- `check-secrets` : les commits de la branche seulement, aucune fuite.

## Ce que le propriétaire doit regarder

1. **Les captures candidates** : `tests/visual/matrix.sh --scales "1 1.25"`, puis comparer `.dev/visual/matrix/` avec la version précédente. Surfaces
   touchées : Dock, menus Réseau et Son, Réglages rapides, Le Fil, galerie de widgets, José, Messages, capsule En cours, menu du bureau, Vue d'ensemble, Réglages, Fichiers en galerie, barres latérales, champs
   de mot de passe, apps GTK.
2. **La fluidité**, sur secteur puis sur batterie : `just gate-frames --real`.
3. **Le verrou, la connexion et une demande de mot de passe**, en clair et en sombre, puis un redémarrage : l'arc doit tourner sous la marque.

## Où on en est

**Tout ce que les deux bancs peuvent montrer a été regardé, et les 75 constats sont corrigés.** Un second passage a pris ce que le premier laissait « non
vérifié » : il a donné les constats 051 à 058, dont le seul P1. Un troisième a corrigé ce qui restait noté sans l'être : 059 à 062. Les captures de la
matrice, regardées une à une, ont donné 063 et 064. Un dernier passage a pris les cases que seuls des tests couvraient, en se servant de chaque surface
au ralenti (durées × 12) : 065 à 073. Puis chaque surface a été parcourue au clavier, avec des anneaux qui disent eux-mêmes quand une vue les coupe :
074 et 075. Il reste ce qui demande le portable, un vrai téléphone ou une autre personne. Par partie du mandat :

| Partie | Fait | Manque |
|---|---|---|
| 1. Inventaire | une ligne par surface, avec ses états, son banc et le scénario qui la prend, ou ce qu'il faudrait pour la prendre | rien |
| 2. Fondations | les contrôles ; la Brume à ses trois niveaux sur chaque fond | rien |
| 3. Composants | la galerie, cinq échelles, clair, sombre, contraste renforcé | rien |
| 4. Shell | la base et chaque variante, Dock à gauche et à droite, Dense, échelle 2 | rien |
| 5. Apps et Réglages | 52 pages en clair et en sombre, toutes les apps, un téléphone simulé, le catalogue d'Arch | un vrai téléphone, le catalogue signé |
| 6. Session et autres | arrêt, connexion, verrou, mots de passe, portail, mise à jour, GTK, Qt, Chromium, Firefox | rien |
| 7. Mouvement | au ralenti, image par image, et sous Réduire les animations | la cadence |
| 8. Entre les surfaces | le tableau des apps, les sources publiques, le coût comparé à `main` | le coût, sur une vraie machine |
| 9. Corriger | 75 constats sur 75 | rien |
| 10. Clore | ce document, § 16.3, la relecture R12 par un agent, la liste du propriétaire | les captures approuvées |

La pull request reste en brouillon.

Reprendre par : la liste du propriétaire ci-dessus.
