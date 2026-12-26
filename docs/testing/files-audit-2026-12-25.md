# Audit de Fichiers, Grassfield 1.0.0-rc14 : face aux meilleurs gestionnaires de fichiers

| | |
|---|---|
| **Date** | 25 décembre 2026 |
| **Version auditée** | `1.0.0-rc14`, branche principale à `219f8fe` |
| **Demande** | « Je veux que tu audites les fonctionnalités du gestionnaire de fichiers de Grassfield. Si toutes les fonctionnalités de niveau tout tier 1% mondial sont là. S'il peut rivaliser avec le Finder de macOS et ce qu'il faut pour atteindre ce niveau » |
| **Périmètre** | Fichiers (`apps/files/`), Regard et la Visionneuse (`apps/preview/`), les panneaux Ouvrir et Enregistrer, et ce qui les relie à la session |
| **Référentiel** | `docs/cahier-des-charges.md` v2.0, ADR-0068, `docs/design-system.md`, `docs/specs/files.md`, `docs/specs/preview.md`, `CLAUDE.md` |
| **Langue** | Français, comme les audits du 9 et du 12 décembre : document de travail pour le propriétaire. |
| **Statut** | Constat. Rien n'est corrigé ici. Les corrections suivent en pull requests (§ 8) ; la consigne de la session qui les mène est dans `docs/testing/files-audit-2026-12-25-prompt.md`. |

---

## 1. Verdict

**Non, pas encore.** Fichiers a l'étendue d'un grand gestionnaire de fichiers, pas encore sa profondeur. La base est
large, prudente et bien testée.

| Question du propriétaire | Réponse |
|---|---|
| Toutes les fonctions du « 1 % mondial » sont-elles là ? | **Non.** Sur 82 fonctions passées en revue (§ 5), 32 sont présentes, 10 partielles et 40 absentes. |
| Peut-il rivaliser avec le Finder ? | **Sur l'étendue, oui. Au quotidien, pas encore.** La grille du projet (`docs/specs/files.md`, 87 lignes FP) compte 62 lignes faites. Mais la recherche ignore les fichiers du jour, la taille des icônes est fixe, la liste ne se déplie pas et rien ne se rouvre au lancement. |
| Que faut-il pour y arriver ? | **Trois étapes** (§ 8) : neuf défauts à corriger, onze chantiers pour égaler le Finder, neuf pour le dépasser. |

Aucun classement mondial des gestionnaires de fichiers n'existe. « Le 1 % » est lu ici comme ce que font les meilleurs :
Finder, Folio, Dolphin, Nautilus, Directory Opus et ForkLift réunis. La liste penche donc exprès vers ce qui manque.
Elle mesure un écart, ce n'est pas une note.

**Le rival le plus proche n'est pas le Finder, c'est Folio**, le gestionnaire qu'Omarchy 4.6.3 installe à la place de
Nautilus (§ 3.1). Ni le code ni la documentation de Grassfield n'en parlent.

## 2. Méthode et limites

- Fichiers et la Visionneuse ont été compilés depuis ce commit dans un système Arch isolé, puis utilisés à l'écran, sous
  X11 et en rendu logiciel (annexe A). Folio 0.8.7, Dolphin 26.12 et Nautilus 51.2 y ont été essayés sur les mêmes
  dossiers.
- Tests lancés : `files-unit-tests` (363 tests, 361 réussis, 2 ignorés), `files-kio-tests` (125 réussis),
  `preview-unit-tests` (42 réussis) et 29 fichiers de tests QML (Fichiers, panneaux, Visionneuse), tous réussis. **Non
  lancés** : `just check`, `just check-quick`, `just test`.
- Chaque constat porte sa preuve :
  - **Vu** : constaté à l'écran, dans ce banc ;
  - **Tests** : couvert par des tests lancés pendant l'audit ;
  - **Code** : lu dans les sources ;
  - **Spéc.** : écrit par le projet, non revérifié.
- Le Finder, Directory Opus et ForkLift sont jugés sur leur documentation officielle (annexe B). Ils n'ont pas été
  essayés.
- Le Finder sert d'étalon parce que la question porte sur lui. Il ne justifie aucune forme (`CLAUDE.md` § 2, ADR-0068) :
  une fonction ajoutée se justifie par l'habitude qu'elle sert, et prend une forme Grassfield.
- **Non vérifié** : une vraie session (Hyprland, carte graphique, matériel de référence) ; clés USB, disques chiffrés et
  téléphones ; Orca à l'écoute ; SMB, FTP, WebDAV et NFS ; un envoi LocalSend réel. La liste des vérifications à faire
  est au § 9.

## 3. Face aux autres gestionnaires

### 3.1 Folio, déjà installé sur les machines à jour

Omarchy 4.6.3 remplace Nautilus par son propre gestionnaire, Folio (nom affiché : « Files »), écrit lui aussi avec
Qt 6 : migration `1794330979.sh`, « Replace Nautilus with Files as the file manager », sauf quand un autre paquet
retient Nautilus.

| Source | Ce que Folio 0.8.7 fait et que Fichiers ne fait pas |
|---|---|
| Essayé | Taille des icônes à la molette, dossiers dépliés dans la liste, vignettes et nombre d'éléments dans la liste, Espace sur un dossier ou une archive, « Afficher dans le dossier » |
| Ses fichiers d'aide | Deux volets ; greffons, dont Tailscale, Dropbox et Transcode |
| Ses textes d'interface | File de transferts, formatage d'un disque, gravure d'une image |

Aucune trace, ni dans cette aide ni dans ces textes, de ce que Fichiers a déjà : onglets, galerie, tags, recherches
enregistrées, renommage par lot.

### 3.2 Vitesse et mémoire

Médiane de trois essais, fichiers vides, conteneur à 4 cœurs, rendu logiciel. À lire comme une comparaison entre
applications, pas comme la vitesse d'une vraie machine. « Repos » : du lancement au retour au calme.

| | Fenêtre (2 000 / 50 000) | Repos (2 000 / 50 000) | Processeur (50 000) | Mémoire PSS (2 000 / 50 000) |
|---|---|---|---|---|
| **Fichiers** | 0,35 s / 0,39 s | 0,95 s / **2,63 s** | 3,47 s | 225 Mo / **278 Mo** |
| Folio 0.8.7 | 0,25 s / 0,25 s | 0,67 s / 0,70 s | 0,69 s | 190 Mo / 235 Mo |
| Dolphin 26.12 | 0,26 s / 0,26 s | 0,68 s / 1,30 s | 1,51 s | 73 Mo / 119 Mo |
| Nautilus 51.2 | 0,51 s / 0,48 s | 1,13 s / 2,34 s | 2,64 s | 171 Mo / 239 Mo |

Dans Fichiers : 1,74 s au repos avec 10 000 éléments, 2,31 s de processeur pour retrier 50 000 éléments, 0,13 s pour
tout sélectionner. Regard s'ouvre en 0,21 s, contre 0,19 s dans Folio. Chaque lancement crée un processus de plus,
d'environ 150 Mo.

## 4. Neuf défauts à corriger d'abord

Ce sont ceux qu'un utilisateur rencontre dès les premiers jours, du plus grave au plus léger. Tailles : **S**, un
changement ciblé ; **M**, plusieurs vues ou un modèle ; **L**, un lot à part, à découper.

### E1.1 La recherche oublie des fichiers sans le dire (M, amende l'ADR-0027)

**Vu**, quatre cas :
1. Sans `localsearch`, comme sur une machine Omarchy par défaut, un PDF arrivé dans Téléchargements depuis la dernière
   mise à jour de `plocate` donne « No results ». Cette base est refaite une fois par jour, et Omarchy ne le fait que
   sur secteur (`ConditionACPower=true`) : un portable sur batterie attend plus longtemps.
2. Avec `localsearch` 3.12.0, 2 fichiers montrés sur 3 : le troisième est dans un dossier qui contient `.git`, que
   l'index saute. `plocate` avait les trois, mais Fichiers ne l'interroge que si l'index ne trouve rien.
3. « Cet ordinateur » s'arrête au dossier personnel.
4. Une recherche dans le contenu, sans `localsearch`, affiche « No results ». La vraie raison (« Contents can't be
   searched… ») n'est écrite que dans la barre d'état, masquée par défaut. Il en va de même du message « the search
   stopped early » (code).

**Cause.** `apps/files/src/filesearch.cpp:262-306` : l'index, sinon `plocate`, sinon le parcours du disque ; la première
réponse arrête la chaîne. `foldermodel.cpp:573-583` : la racine est le dossier personnel. `BrowserWindow.qml:1112` et
`:1148-1153` : les messages dans la barre d'état ; `FolderState.qml:25` : « No results » dans tous les cas.
`shell/search/Search.qml:512-549` suit la même chaîne (code lu, non essayé), et l'ADR-0027 veut que les deux changent
ensemble.

**À faire.** Réunir les réponses de l'index et de `plocate`, les montrer tout de suite, puis les compléter par le
parcours borné du dossier personnel, qui existe déjà (`walk()`). Dire au centre de la fenêtre pourquoi la liste est vide
ou incomplète, sans dépendre de la barre d'état. Donner à la portée un nom exact, ou l'étendre aux volumes montés. Pour
le contenu sans index : `ripgrep` est déjà installé par `kio-extras`, une recherche bornée au dossier affiché est
possible sans nouvelle dépendance ; à trancher dans l'amendement de l'ADR.

**Tests à étendre.** `tests/unit/files/tst_search.cpp`, `tests/unit/tst_filesbrowser.qml` (`test_searchAsYouType`),
`tests/unit/tst_searchranking.qml`, `tests/shell/search_chips/`.

### E1.2 « Afficher dans le dossier » ouvre Folio (M, nouvel ADR)

**Vu.** Fichiers ouvert, l'appel `org.freedesktop.FileManager1.ShowItems`, celui qu'envoient les navigateurs, a ouvert
Folio. Les dossiers ouverts par `xdg-open` vont bien à Fichiers (liste `grassfield-mimeapps.list` de la session).

**Cause.** Rien dans le dépôt ne fournit cette interface : `packaging/dbus/` ne contient que les services du portail, et
`apps/files/src/main.cpp:112-116` n'a pas d'option pour sélectionner un fichier. Folio déclare le nom dans
`/usr/share/dbus-1/services/org.omarchy.folio.FileManager1.service`.

**À faire.** Répondre à `ShowFolders`, `ShowItems` et `ShowItemProperties` : ouvrir le dossier parent, sélectionner le
fichier, ou montrer sa fiche. Modèle du dépôt : `packaging/systemd/grassfield-portal.service` (`Type=dbus`,
`ConditionEnvironment=GRASSFIELD_SESSION=1`, arrêt après 60 s) et son test `tests/integration/portal_filechooser.sh`.

**Voie essayée.** Un second fichier dans `/usr/share/dbus-1/services/` ne convient pas : rien ne garantit lequel gagne,
et la session Omarchy perdrait Folio. Un fichier que la session Grassfield écrit à son ouverture dans
`$XDG_RUNTIME_DIR/dbus-1/services/`, suivi de `ReloadConfig`, passe avant celui de Folio ; retiré à la fermeture, il
rend la main. Vérifié sur un bus privé avec `dbus-broker` 37, celui d'Arch par défaut, et avec `dbus-daemon` 1.16.6.
Reste à le voir dans une vraie session.

**Tests à étendre.** `tests/unit/files/tst_fileslaunch.cpp`, `tests/unit/tst_filesbrowser.qml` ; un test d'intégration
sur le modèle du portail.

### E1.3 Regard mène à trois impasses (M)

**Vu.** Espace ne fait rien sur un dossier ni sur un fichier d'un serveur, sans message. Sur un document Excel ou Word,
Regard dit « There is no preview for this kind of file. » et son bouton « Open with Viewer » ouvre la Visionneuse, qui
répète la phrase. Folio invite à ouvrir le fichier avec Entrée.

**Cause.** `apps/files/src/filesapp.cpp:1880-1889` ne garde que les fichiers ordinaires locaux et s'arrête sans rien
dire ; `apps/preview/src/previewlogic.cpp:140-161` ne connaît que PDF, texte, image, vidéo et audio ;
`apps/preview/qml/Glance.qml:298` écrit le bouton en dur.

**À faire.** Un dossier montre son nom, son nombre d'éléments, sa taille et ses premières vignettes. Un fichier distant
explique quoi faire. Un type sans aperçu montre son icône, sa taille et un bouton au nom de l'application par défaut,
qui passe par le contrôle avant ouverture de Fichiers (`launchguard.cpp`), jamais à côté.

**Tests à étendre.** `tests/unit/tst_previewglance.qml`, `tst_previewviewer.qml`,
`tests/unit/preview/tst_previewapp.cpp`, `tst_previewlogic.cpp`.

### E1.4 Clés USB et disques chiffrés sur Omarchy 4.6.3 (M, à confirmer sur machine)

**Déduit des paquets et du code, non essayé.** Grassfield monte les clés avec `udiskie`, dépendance facultative. Une
installation neuve d'Omarchy 4.6.3 ne l'a plus : `omarchy-drive-automount` le remplace, lancé par l'autostart d'Omarchy,
que la session Grassfield ne charge pas. `grassfield-automount.service:10` (`ConditionPathExists=/usr/bin/udiskie`)
saute alors l'unité, et une clé branchée n'est pas montée d'office. Une machine mise à jour garde `udiskie`.

**Aussi, dans le code** : un volume chiffré verrouillé n'apparaît pas dans la barre latérale (`placesmodel.cpp:644`) ;
un volume monté qui n'est pas amovible ne peut pas être démonté (`placesmodel.cpp:655` et `:958`,
`Sidebar.qml:402-407`).

**À faire.** Rendre `udiskie` ferme (décision 6), montrer les volumes verrouillés avec leur demande de mot de passe,
proposer Démonter sur tout volume monté. Ce qui touche `grassfield-askpass` relève de la revue de sécurité (R12).

**Tests à étendre.** `tests/unit/files/tst_volumelogic.cpp`, `tests/unit/tst_filessidebar.qml`.

### E1.5 L'espace coupe la frappe d'un nom (S)

**Vu.** Taper « Photo 7 » ouvre Regard sur « Photo 1.jpg ». Tout nom qui contient une espace est touché.

**Cause.** `apps/files/qml/BrowserTab.qml:957-962` traite Espace avant la recherche par frappe (`:999-1010`).

**À faire.** Tant qu'une frappe est en cours (`typeBuffer` rempli, délai `Tokens.filesTypeaheadResetMs` non écoulé),
l'espace complète le nom. Sinon, il ouvre Regard. Test : `tests/unit/tst_filesbrowser.qml`.

### E1.6 Trois éléments, trois fiches (M)

**Vu.** « Afficher la fiche » ouvre une fenêtre par élément, sans total, et s'arrête à dix sans prévenir
(`BrowserTab.qml:704-715`).

**À faire.** Une fiche commune : nombre, taille totale, dates extrêmes, tags et droits partagés. Tests :
`tests/unit/tst_filesinfoapp.qml`, `tests/unit/files/tst_permissionlogic.cpp`.

### E1.7 La barre d'état tait la taille (S)

**Vu.** « 3 of 13 items selected », sans dire combien cela pèse (`BrowserWindow.qml:1144`). Le modèle n'expose que
`selectedCount` (`foldermodel.h:164`), et la barre est masquée par défaut.

**À faire.** Ajouter la taille des fichiers sélectionnés, en disant quand des dossiers ne sont pas comptés. Test :
`tests/unit/tst_filesbrowser.qml`.

### E1.8 Le glisser manque de repères (S)

**Vu.** Une seule image pour trois fichiers (`IconView.qml:171-176`, `FileList.qml:560`, `ColumnView.qml:117-119`,
`GalleryView.qml:488`). La liste ne défile pas quand on tient un fichier au bord : `FileList.qml:63-69` ne le fait que
pour le cadre de sélection. Folio et Dolphin n'ont pas défilé non plus dans ce banc : à revoir en vraie session.

**À faire.** Le nombre d'éléments sur l'image glissée, dans une forme commune aux quatre vues, et le défilement au bord.
Tests : `tst_filesbrowser.qml`, `tst_filescolumns.qml`, `tst_filesgallery.qml`.

### E1.9 Vignettes PDF et vidéo non garanties (S)

**Constat.** `packaging/arch/PKGBUILD:298-299` dit que `kio-extras` fournit les vignettes PDF et vidéo. Le paquet d'Arch
ne contient ni l'un ni l'autre. **Vu** : elles marchent grâce à deux outils installés par Omarchy, `papers` et
`ffmpegthumbnailer`, que le paquet ne déclare pas. Regard lit les photos HEIC par `kimageformats`, facultatif.

**À faire.** Déclarer ces outils (décision 6) et corriger le commentaire. Plus tard, Qt PDF, que la Visionneuse utilise
déjà, pourrait produire les vignettes PDF sans `papers`. Contrôle : `just check-licenses` et la construction du paquet.

## 5. La grille, fonction par fonction

« Ailleurs » cite qui le fait déjà, d'après un essai, une documentation officielle ou la grille du projet. Un tiret :
non vérifié, ou propre à Grassfield.

| N° | Fonction | État | Constat | Ailleurs |
|---|---|---|---|---|
| | **Vues** | | | |
| 1 | Icônes, liste, colonnes et galerie | présente | Vu. | Finder |
| 2 | Vue, tri et groupes retenus par dossier | présente | Tests. | Finder |
| 3 | Huit critères de tri et de groupement, dossiers en tête | présente | Tests. | Finder |
| 4 | Dossiers dépliés dans la liste | **absente** | Vu. Manque connu du projet (FP-34). | Finder, Folio, Dolphin |
| 5 | Colonnes de la liste au choix, déplaçables, élargissables | **absente** | Vu : quatre colonnes fixes (`FileList.qml:124`). | Finder |
| 6 | Taille des icônes réglable | **absente** | Vu : ni molette, ni clavier, ni curseur. | Finder, Folio |
| 7 | Options de présentation, « Utiliser par défaut » | **absente** | Code. FP-47 et FP-86. | Finder |
| 8 | Vignettes dans la liste et les colonnes | **absente** | Vu : icône de type seulement. | Folio, Dolphin |
| 9 | Contenu ou taille des dossiers dans la liste | **absente** | Vu : deux tirets. | Folio, Dolphin, Nautilus, Opus |
| 10 | Largeur réglable : barre latérale, colonnes, volet | **absente** | Code : largeurs fixes. | Finder |
| 11 | Placement libre des icônes | **absente** | Code. FP-48, non prévu. | Finder |
| | **Fenêtres et navigation** | | | |
| 12 | Onglets : réordonner, détacher, fusionner, rouvrir | présente | Tests. | Dolphin, Opus |
| 13 | Chemin cliquable qui accepte les dépôts | présente | Code. | — |
| 14 | Aller au dossier, avec complétion | présente | Vu, tests. | Finder |
| 15 | Menus complets dans la barre de menus | présente | Tests des menus. Liaison avec la barre du shell non essayée ici. | Finder |
| 16 | Barre latérale : favoris, recherches, tags, volumes | **partielle** | Spéc. : emplacements standard impossibles à réordonner. | Finder |
| 17 | Fenêtres et onglets rouverts au lancement | **absente** | Code. FP-16. | Finder |
| 18 | Deux volets côte à côte | **absente** | Code. | Folio, Dolphin, Opus, ForkLift |
| 19 | Réglages de l'application | **absente** | Code. FP-31. | Finder |
| 20 | Barre d'outils personnalisable | **absente** | Code. FP-24. | Finder |
| | **Sélection et glisser** | | | |
| 21 | Dossiers qui s'ouvrent au survol | présente | Vu : l'attente se remplit en ligne d'horizon sous la cible. | — |
| 22 | Touches pour copier, déplacer ou lier au dépôt | présente | Tests. | Finder |
| 23 | Atteindre un fichier en tapant son nom | **partielle** | Vu : l'espace ouvre Regard au milieu du nom. | — |
| 24 | Nombre d'éléments sur l'image glissée | **absente** | Vu : une seule image pour trois fichiers. | Nautilus |
| 25 | Défilement au bord pendant un glisser | **absente** | Vu. Folio et Dolphin n'ont pas défilé non plus dans mon essai. | — |
| 26 | Taille totale de la sélection | **absente** | Vu : le nombre seulement. | Dolphin, ForkLift |
| | **Opérations** | | | |
| 27 | Copier, couper, coller, dupliquer, lier | présente | Vu, tests. | Finder, Folio |
| 28 | Conflits : remplacer, garder les deux, fusionner, tout appliquer | présente | Tests. | Folio, ForkLift |
| 29 | Corbeille : remettre, vider, supprimer tout de suite | présente | Vu : vidage et suppression directe essayés, jamais exercés selon la spéc. | Finder |
| 30 | Suivi des copies, même après la fermeture de la fenêtre | présente | Vu : 24 000 fichiers copiés, l'application s'arrête ensuite. | — |
| 31 | Zip en création ; zip, tar et 7z en extraction | présente | Tests. | Folio |
| 32 | Annuler et rétablir | **partielle** | Vu pour la corbeille. Tags, rotation et « Remettre » exclus. | Finder, Folio |
| 33 | Renommage par lot | **partielle** | Code : trois modes comme le Finder, un seul nom d'exemple, ni casse ni expression régulière. | ForkLift, Opus |
| 34 | Pause, reprise, file d'attente des transferts | **absente** | Code : arrêt seulement. | Opus, Folio (file) |
| 35 | Comparer ou synchroniser deux dossiers | **absente** | Code. | Opus, ForkLift |
| 36 | Trouver les doublons | **absente** | Code. | Opus |
| 37 | Nouveau fichier ou modèle | **absente** | Code. | Nautilus |
| 38 | Corbeille vidée après 30 jours | **absente** | Code. FP-31. | Finder |
| 39 | Avertissement quand l'extension change | **absente** | Code. FP-31. | Finder |
| 40 | Accès administrateur | **absente** | Code. Prévu par l'ADR-0028, non construit. | — |
| | **Regard** | | | |
| 41 | Images, PDF, texte, code, Markdown, audio, vidéo | présente | Vu. Le Finder gagne le Markdown avec macOS 27.3. | Finder, Folio |
| 42 | Texte et codes QR sélectionnables dans les images | présente | Tests. | — |
| 43 | Ouverture rapide | présente | Vu : 0,21 s, contre 0,19 s pour Folio. | Folio |
| 44 | Rotation, annotation, découpe | **partielle** | Code. FP-38 : rotation seulement, depuis le volet. | Finder |
| 45 | Dossiers et archives | **absente** | Vu : rien ne se passe sur un dossier. | Folio |
| 46 | Documents bureautiques | **absente** | Vu : « pas d'aperçu », puis une impasse. | Finder |
| 47 | Fichiers d'un serveur | **absente** | Vu : aucune réaction, aucun message. | — |
| 48 | Sélection qui suit l'aperçu | **absente** | Vu : la sélection reste sur le premier fichier. | — |
| 49 | Plein écran, planche de plusieurs éléments | **absente** | Code. FP-45. La Visionneuse a un diaporama en plein écran. | Finder |
| | **Fiche et informations** | | | |
| 50 | Dates, tags, ouverture par défaut, droits | présente | Vu, tests. | Finder |
| 51 | Couleur et emoji d'un dossier | présente | Tests. | — |
| 52 | Une seule fiche pour plusieurs éléments | **absente** | Vu : une fenêtre par élément, dix au plus. | Finder |
| 53 | Appareil photo, durée, nombre de pages | **absente** | Code (`PreviewPane.qml:343`). | Finder, Opus |
| 54 | Commentaires, nom et extension | **absente** | Code. FP-60. | — |
| | **Recherche et tags** | | | |
| 55 | Recherche en tapant, par portée et par critères | présente | Vu. | Finder |
| 56 | Recherches enregistrées dans la barre latérale | présente | Tests. | Finder |
| 57 | Tags colorés et cherchables | présente | Tests. | Finder |
| 58 | Recherche dans le contenu | **partielle** | Vu : « No results » sans `localsearch`, qu'Omarchy n'installe pas. | — |
| 59 | Liste de résultats complète | **partielle** | Vu : un fichier du jour manque sans `localsearch`, un fichier de projet Git manque avec. | — |
| 60 | « Cet ordinateur » au-delà du dossier personnel | **absente** | Vu. | — |
| 61 | Résultats mis à jour en direct | **absente** | Spéc. | — |
| | **Disques et appareils** | | | |
| 62 | Serveurs SFTP, SMB, FTP, WebDAV, NFS, avec favoris | présente | Vu pour SFTP. | Folio, ForkLift |
| 63 | Envoi à un appareil proche (LocalSend) | présente | Tests du menu et des refus. Jamais envoyé pour de vrai. | Folio |
| 64 | Disques chiffrés | **partielle** | Code : par `udiskie` seulement, invisibles dans la barre latérale. | — |
| 65 | Clés USB montées d'office sur Omarchy 4.6.3 | **partielle** | Déduit des paquets, non essayé : il faut `udiskie`, absent d'une installation neuve. | — |
| 66 | Démonter un disque interne | **absente** | Code (`placesmodel.cpp:958`). | — |
| 67 | Formater un disque, y écrire une image | **absente** | Code. Omarchy fournit GNOME Disques. | Folio |
| 68 | Téléphones et appareils photo | **absente** | Code. | — |
| 69 | Services en nuage | **absente** | Code. | Folio, ForkLift |
| | **Intégration et extension** | | | |
| 70 | Panneaux Ouvrir et Enregistrer des autres applications | présente | Tests. | Finder, Folio |
| 71 | Terminal dans le dossier | présente | Vu dans le menu. | Folio, Dolphin |
| 72 | « Afficher dans le dossier » depuis une autre application | **absente** | Vu : c'est Folio qui s'ouvre. | Folio, Nautilus, Dolphin |
| 73 | Actions, scripts et extensions de l'utilisateur | **absente** | Code. | Folio, Dolphin, Opus |
| 74 | État Git des fichiers | **absente** | Code. | Dolphin |
| | **Accessibilité et langue** | | | |
| 75 | Tout au clavier | présente | Spéc., en partie vu. | Finder, Folio |
| 76 | Français complet | présente | Vu, en 1366 × 768. | Finder |
| 77 | Lecteur d'écran | **partielle** | Vu : aucun contrôle visible sans nom. Jamais écouté avec Orca. | Finder |
| 78 | Écriture de droite à gauche | **absente** | Relevé par l'audit d'interface du 9 décembre, hors cahier. | — |
| | **Sécurité et intégrité** | | | |
| 79 | Contrôle avant d'ouvrir un programme ou un fichier déguisé | présente | Tests. | — |
| 80 | Aperçus bornés face aux fichiers piégés | présente | Tests. | — |
| 81 | Noms Unicode ambigus, montages lents | présente | Tests. | — |
| 82 | « Annuler » par défaut avant d'effacer | présente | Vu. | — |

## 6. Ce qui est déjà juste (à protéger)

Une correction qui casse l'un de ces points n'est pas une correction.

- **Vues et navigation** : quatre vues, huit critères de tri et de groupement, vue retenue par dossier ; onglets à
  réordonner, détacher, fusionner et rouvrir ; Aller au dossier avec complétion.
- **Organisation** : tags cherchables, recherches enregistrées, couleur et emoji d'un dossier.
- **Opérations** : feuilles de conflit avec fusion, annulation, copie de 24 000 fichiers qui survit à la fermeture de la
  fenêtre, puis application qui s'arrête d'elle-même.
- **Corbeille** : vidage et suppression directe essayés à l'écran ; « Annuler » est le bouton par défaut.
- **Regard** : Markdown, texte et codes QR dans les images, ouverture en 0,21 s.
- **Sécurité** : contrôle avant ouverture (`launchguard.cpp`), aperçus bornés face aux fichiers piégés, noms Unicode
  ambigus, montages lents gardés hors du fil de l'interface.
- **Langue et accessibilité** : français complet en 1366 × 768, noms et rôles exposés sur tous les contrôles visibles.
- **Forme** : l'attente au survol d'un dossier se remplit en ligne d'horizon sous la cible. C'est une forme de
  Grassfield, à étendre plutôt qu'à remplacer.

## 7. Décisions à demander au propriétaire

| N° | Question | Recommandation | Raison | Avant |
|---|---|---|---|---|
| 1 | **La cible.** Le cahier n'a aucune règle sur Fichiers, et `docs/specs/files.md:534` vise encore « the macOS 27 Finder on Linux », but aboli par l'ADR-0068. | Une section « Fichiers et Regard » au cahier, avec ses règles R-x.y. | Sans règle, chaque pull request de l'étape 2 rejoue le débat. | Étape 2 |
| 2 | **La place de Folio.** | Dans une session Grassfield, Fichiers répond seul. Folio reste installé et garde la session Omarchy. | Deux gestionnaires qui répondent au même geste, c'est un défaut visible chaque jour. | E1.2 |
| 3 | **L'index.** `localsearch` est facultatif et absent d'Omarchy. | Ne pas en faire une dépendance : l'index accélère, le parcours du disque complète. | Ce serait un service de plus en tâche de fond. Le parcours borné donne déjà les noms, et `ripgrep`, déjà installé, peut lire le contenu d'un dossier. | E1.1 |
| 4 | **L'aperçu bureautique.** LibreOffice est fourni par Omarchy et sait convertir en PDF. | Oui, dans un processus isolé (`bubblewrap`, déjà une dépendance), sans réseau, borné en temps et en mémoire. | Un document reçu est un fichier non fiable : revue de sécurité. | E2.3 |
| 5 | **Les deux volets.** Folio, Dolphin, Directory Opus et ForkLift les ont. | Oui, à l'étape 3, dans une forme propre à Grassfield. | Utile à qui range beaucoup, inutile tant que la liste n'est pas complète. | E3.1 |
| 6 | **Les dépendances.** | Rendre fermes `udiskie` (1 Mo), `kimageformats` (3 Mo) et `ffmpegthumbnailer` (0,3 Mo, déjà dans Omarchy). Déclarer `papers` facultatif, avec son rôle. | `papers` est une application que chacun peut vouloir retirer. Lancer `omarchy-drive-automount` à la place d'`udiskie` serait plus léger, mais c'est une commande interne d'Omarchy, et sa demande de mot de passe passe par le shell d'Omarchy, absent de la session Grassfield. | E1.4, E1.9 |

## 8. Plan

### 8.1 Découpage

- Une pull request par ligne. Une ligne L se découpe en plusieurs ; une pull request ne mélange pas deux lignes.
- `BrowserTab.qml`, `BrowserWindow.qml`, `FileList.qml` et `foldermodel.*` servent à presque toutes les lignes : pas
  deux pull requests en parallèle sur le même fichier. On les empile, en le disant.
- La colonne **Suivi** est tenue dans une pull request à part, pour que les autres ne se gênent pas : le numéro de la
  pull request, ou « déjà résolu », « non vérifié », « reporté », avec la raison.
- Les tailles sont relatives. Ce plan ne donne pas de durée.

### 8.2 Étape 0 : les préalables

| Id | Pull request | Contenu | Taille | Suivi |
|---|---|---|---|---|
| E0.1 | Décisions et règles | Les six décisions du § 7 au cahier, § 13 (Q-60 et suivantes) ; la section « Fichiers et Regard » et ses règles R-x.y | S | PR n° 139 |
| E0.2 | Documentation | Les lignes D1 à D6 du § 10 ; un renvoi vers cet audit dans `docs/specs/files.md` | S | PR n° 141 |

### 8.3 Étape 1 : les neuf défauts

Le détail de chaque ligne est au § 4.

| Id | Pull request | Dépend de | Taille | Suivi |
|---|---|---|---|---|
| E1.1 | Une recherche complète, qui dit ce qu'elle ne sait pas (Fichiers et Recherche du shell) | décision 3 ; amende l'ADR-0027 | M | PR n° 147 (noms) et n° 148 (contenu) |
| E1.2 | « Afficher dans le dossier » dans Fichiers | décision 2 ; nouvel ADR | M | PR n° 149, **revue de sécurité** (ADR-0082) |
| E1.3 | Regard sans impasse | — | M | PR n° 152 (ADR-0083) |
| E1.4 | Clés USB, volumes verrouillés, Démonter | décision 6 ; R12 si `grassfield-askpass` change | M | PR n° 150 ; PR n° 151 pour le mot de passe, **revue R12**. Non vérifié sur un vrai disque : V2, V3 |
| E1.5 | L'espace dans un nom tapé | — | S | PR n° 142 |
| E1.6 | Une fiche pour plusieurs éléments | — | M | PR n° 145 |
| E1.7 | La taille de la sélection | — | S | PR n° 143 |
| E1.8 | Le nombre d'éléments glissés et le défilement au bord | — | S | PR n° 144. Non vérifié sous Wayland : V10 |
| E1.9 | Les dépendances des vignettes | décision 6 | S | PR n° 146 (note sur EPS et Ghostscript pour la revue de sécurité) |

### 8.4 Étape 2 : égaler le Finder

| Id | Pull request | Contenu | Où | Dépend de | Taille | Suivi |
|---|---|---|---|---|---|---|
| E2.1 | Liste complète | Colonnes au choix, déplaçables et élargissables ; vignettes et nombre d'éléments des dossiers ; dossiers dépliés sur place. Une pull request pour chacun des trois. | `FileList.qml`, `foldermodel.*`, `folderviews.*` | E1.7, E1.8 | L | PR n° 154 (colonnes), n° 155 (vignettes et nombre d'éléments) et n° 156 (dossiers dépliés) |
| E2.2 | Taille et options de présentation | Taille des icônes par molette, clavier et curseur ; options par dossier ; « Utiliser par défaut » | `IconView.qml`, `folderviews.*`, jetons | E0.1 | M | PR n° 158 |
| E2.3 | Regard au complet | a) plein écran, planche, sélection de Fichiers qui suit ; b) documents bureautiques dans un processus isolé, **revue de sécurité** | `apps/preview/`, `filesapp.cpp` | E1.3 ; décision 4 pour b) | L | a) PR n° 159 (ADR-0084) ; b) PR n° 160, **revue de sécurité** (ADR-0085). Non vérifié sous Hyprland : V15, V16 |
| E2.4 | Tout retrouver au lancement | Fenêtres et onglets rouverts ; un seul processus pour toutes les fenêtres | `main.cpp`, `filesapp.cpp` | E1.2 | M | PR n° 162 (un seul processus, ADR-0086) et n° 163 (fenêtres et onglets). Non vérifié après une vraie déconnexion : V17 |
| E2.5 | Réglages de Fichiers | Dossier d'ouverture, corbeille à 30 jours, avertissement quand l'extension change, portée de recherche, barre latérale | `GlobalMenu.qml` (décision F-10), ADR-0020 | E1.1 | M | PR n° 164 (réglages) et n° 165 (corbeille à 30 jours) |
| E2.6 | Métadonnées | Appareil photo, durée, pages, commentaires, nom et extension ; fiche qui suit la sélection ; Annuler pour les tags et les commentaires | `InfoWindow.qml`, `PreviewPane.qml`, `batchops.cpp` | E1.6 ; ADR si une dépendance s'ajoute | M | PR n° 166 (commentaires, Annuler), n° 167 (ce que porte le fichier), **revue de sécurité** (ADR-0087), et n° 168 (nom, fiche de sélection) |
| E2.7 | Actions rapides | Annoter, découper, convertir ou réduire une image, créer un PDF ; Annuler pour la rotation | `imagerotate.cpp`, `PreviewPane.qml`, `batchops.cpp` | — | M | PR n° 169 (rotation, Annuler), n° 170 (convertir, réduire, PDF) et n° 171 (annoter, découper) |
| E2.8 | Grands dossiers | Moins d'une seconde au repos pour 50 000 éléments dans le banc (2,63 s aujourd'hui), et moins de mémoire | `foldermodel.*`, `imageproviders.cpp` | E2.1 | M | PR n° 157. Dans le banc, 50 000 fichiers en liste : 4,59 s avant, **0,93 s** après ; mémoire : 316 Mo avant, 286 Mo après |
| E2.9 | Largeurs réglables | Barre latérale, colonnes, volet d'aperçu | `BrowserWindow.qml:782-792`, `ColumnView.qml`, `PreviewPane.qml` | — | S | PR n° 172 |
| E2.10 | Nouveau fichier et modèles | Le dossier Modèles de l'utilisateur ; « Ouvrir dans une nouvelle fenêtre » | `filesapp.cpp`, `BrowserTab.qml`, `GlobalMenu.qml` | — | S | PR n° 173 |
| E2.11 | Orca et matériel réel | Les vérifications V2, V3 et V6 à V8 du § 9, et leurs corrections | machine du propriétaire | E1.4 | S | non vérifié : demande la machine du propriétaire (V2, V3, V6 à V8) |

### 8.5 Étape 3 : entrer dans le 1 %

| Id | Pull request | Contenu | Où | Dépend de | Taille | Suivi |
|---|---|---|---|---|---|---|
| E3.1 | Deux volets | Deux dossiers face à face dans une fenêtre, dans une forme de Grassfield | `BrowserWindow.qml`, `TabBar.qml` | décision 5 ; E2.1 | L | PR n° 174 (deux dossiers) et n° 175 (copier et déplacer vers l'autre) |
| E3.2 | File de transferts | Pause, reprise, ordre, vitesse, bilan à la fin | `ProgressWindow.qml`, `filesapp.cpp`, ADR-0052 | — | L | PR n° 176 (pause, reprise, ordre, vitesse) et n° 177 (bilan). Non vérifié avec le shell : V22 |
| E3.3 | Renommage avancé | Aperçu de tous les noms, expressions régulières, casse, date de prise de vue | `renamelogic.cpp`, `batchops.cpp`, `BrowserWindow.qml:1404-1413` | E2.6 pour la date | M | PR n° 178 |
| E3.4 | Extensions | Actions et scripts déclarés par l'utilisateur, **revue de sécurité** | nouvel ADR | E0.1 | L | PR n° 179, **revue de sécurité** (ADR-0088). Non vérifié sous uwsm : V23 |
| E3.5 | Archives ouvertes comme des dossiers | Parcourir sans extraire (module `archive` de `kio-extras`, déjà installé), leur contenu dans Regard, autres formats en création, mot de passe | `archivelogic.cpp`, `archivejob.cpp`, ADR-0029 | — | M | PR n° 180 (parcourir, ADR-0089), n° 182 (dans Regard) et n° 183 (formats, mot de passe), **revue de sécurité** pour ces deux-là. PR n° 181 : menu d'une sélection, corrigé en chemin |
| E3.6 | Téléphones, nuage, aperçu distant | Dans la barre latérale, comme les autres volumes. Modules `mtp` et `afc` de `kio-extras` déjà installés ; `kio-gdrive` (0,5 Mo) pour Google Drive | `placesmodel.cpp`, `apps/preview/` | E1.3 ; ADR si une dépendance s'ajoute | L | PR n° 184 (serveurs, aperçu distant) et n° 185 (téléphones). Nuage : rien pour l'instant, décision Q-72 (n° 186, ADR-0090 : Google a retiré Drive à KDE) ; `usbmuxd` facultatif (n° 186). Non vérifié sur du matériel : V24, V25 |
| E3.7 | État Git | Un signe par fichier, jamais la couleur seule, calculé hors du fil de l'interface | `foldermodel.*` | E2.1 | M | PR n° 187, **revue de sécurité** (ADR-0091) |
| E3.8 | Comparer, synchroniser, dédoublonner | Entre deux dossiers, ou avec un serveur | nouveau module | E3.1, E3.2 | L | PR n° 188 (comparer), n° 189 (synchroniser) et n° 190 (doublons). Non vérifié avec un téléphone ou SMB : V26 |
| E3.9 | Accès administrateur | L'ADR-0028, avec **revue de sécurité R12** | polkit, `permissionlogic.cpp` | — | L | PR n° 191, **revue R12** (ADR-0092). Non vérifié : la question du système à l'écran, V28 |

### 8.6 Où va chaque manque

Les 50 fonctions absentes ou partielles de la grille. E1.9 et E2.8 n'en viennent pas : ce sont les dépendances (§ 4) et
la vitesse (§ 3.2).

| Fonctions du § 5 | Vont dans | | Fonctions du § 5 | Vont dans |
|---|---|---|---|---|
| 58, 59, 60 | E1.1 | | 32 (tags), 53, 54 | E2.6 |
| 72 | E1.2 | | 32 (rotation), 44 | E2.7 |
| 45 (dossiers), 47 (message) | E1.3 | | 10 | E2.9 |
| 64, 65, 66 | E1.4 | | 37 | E2.10 |
| 23 | E1.5 | | 77 | E2.11 |
| 52 | E1.6 | | 18 | E3.1 |
| 26 | E1.7 | | 34 | E3.2 |
| 24, 25 | E1.8 | | 33 | E3.3 |
| 4, 5, 8, 9 | E2.1 | | 73 | E3.4 |
| 6, 7 | E2.2 | | 45 (archives) | E3.5 |
| 46, 48, 49 | E2.3 | | 47 (aperçu), 68, 69 | E3.6 |
| 17 | E2.4 | | 74 | E3.7 |
| 16, 19, 38, 39 | E2.5 | | 35, 36 | E3.8 |
| 11, 20, 61, 67, 78 | laissées de côté (§ 8.7) | | 40 | E3.9 |

Les lignes ouvertes de la grille du projet (`docs/specs/files.md`) :

| Ligne FP | Va dans | | Ligne FP | Va dans |
|---|---|---|---|---|
| FP-14, FP-47, FP-86 | E2.2 | | FP-60, FP-62 | E1.6, E2.6 |
| FP-16 | E2.4 | | FP-61 | E3.9 |
| FP-27, FP-31 | E2.5 | | FP-82, FP-84 | E2.11 |
| FP-34 | E2.1 | | FP-13 | hors de ce plan : ADR-0026, partie 2 (compositeur) |
| FP-35 | E2.9 | | FP-15 | rien à faire : décision F-10 |
| FP-38 | E2.7 | | FP-24, FP-48, FP-69, FP-72b | laissées de côté (§ 8.7) |
| FP-45 | E1.3, E2.3 | | | |

### 8.7 Laissé de côté

Placement libre des icônes (FP-48), barre d'outils personnalisable (FP-24), jetons dans le champ de recherche (FP-72b)
et impression depuis Fichiers (FP-69) : usage rare au regard du coût. Résultats de recherche mis à jour en direct
(fonction 61) : sans index, il faudrait surveiller tout le dossier personnel. Annuler un « Remettre » : KIO n'en garde
pas la trace. Formatage et carte de l'espace disque : Omarchy fournit déjà GNOME Disques et Disktree. Écriture de droite
à gauche : hors cahier.

## 9. Vérifications en direct (machine du propriétaire)

Le banc ne les remplace pas. Elles se font dans la session Grassfield installée ; elles ne lancent ni le shell ni le
plugin.

| N° | Vérification | Commande ou geste | Attendu après correction |
|---|---|---|---|
| V1 | « Afficher dans le dossier » (n° 149) | `touch ~/essai.txt`, puis `busctl --user call org.freedesktop.FileManager1 /org/freedesktop/FileManager1 org.freedesktop.FileManager1 ShowItems ass 1 "file://$HOME/essai.txt" ""` ; qui répond : `busctl --user status org.freedesktop.FileManager1 \| grep -E "Comm\|Unit"` | Fichiers s'ouvre, le fichier est sélectionné et n'est pas ouvert. Folio répond toujours dans la session Omarchy |
| V2 | Clé USB (n° 150) | `pacman -Q udiskie ; systemctl --user status grassfield-automount.service`, brancher une clé, puis Ctrl+E dessus. « Démonter » d'un disque interne : clic droit dans la barre latérale | La clé apparaît, montée ; Ctrl+E l'éjecte ; un disque interne se démonte et reste dans la liste |
| V3 | Disque chiffré (n° 151) | Brancher une clé LUKS et fermer la demande ; cliquer sur sa ligne, donner un mauvais mot de passe, puis le bon | Elle reste dans la barre latérale avec un cadenas ; le bandeau dit qu'elle reste verrouillée ; puis elle s'ouvre |
| V4 | Fichier du jour | `touch "$(xdg-user-dir DOWNLOAD)/zebre-du-jour.txt"`, puis chercher « zebre » dans Fichiers et dans la Recherche du shell | Trouvé dans les deux |
| V5 | Grand dossier | `mkdir ~/essai-50000 && cd ~/essai-50000 && seq -f 'f%06g.txt' 50000 \| xargs touch`, puis ouvrir ce dossier et le faire défiler | Fluide, ouvert en moins d'une seconde |
| V6 | Lecteur d'écran | Orca lancé, parcourir la barre latérale, une vue, un menu, une feuille de conflit | Chaque contrôle est annoncé |
| V7 | Serveurs | Se connecter en SMB, FTP, WebDAV et NFS ; lister, copier, couper le réseau pendant une copie | Une erreur lisible, aucune fenêtre figée |
| V8 | LocalSend | Envoyer un fichier à un téléphone | Il arrive |
| V9 | Menus | Ouvrir les menus de Fichiers dans la barre du shell | Complets, et ils suivent la sélection |
| V10 | Glisser au bord, plusieurs éléments (n° 144) | Sélectionner trois fichiers, les tenir au bord bas d'une longue liste | Le nombre suit le pointeur, la liste défile |
| V11 | Regard répond à tout (n° 152) | Espace sur un dossier, un tableur, un programme, puis « Ouvrir avec… » ; la même chose depuis le bureau | Une fiche à chaque fois ; l'application passe au premier plan ; rien ne s'exécute |
| V12 | Mise à jour du paquet (n° 146) | `pacman -Qi grassfield \| grep -A6 -E "Depends\|Dépend"` après la mise à jour | udiskie, kimageformats et ffmpegthumbnailer présents ; les vignettes PDF et vidéo aussi |
| V13 | Index facultatif (n° 147, n° 148) | `localsearch status`, puis une recherche dans Fichiers avec l'index, et sans (`systemctl --user stop localsearch-3.service`) | Les mêmes fichiers dans les deux cas ; sans index, un message le dit pour la recherche dans le contenu |
| V14 | Contraste renforcé et échelle 1,25 | Réglages › Accessibilité, puis Écrans | La fiche de plusieurs éléments, le cadenas, le nombre glissé et les fiches de Regard restent lisibles |
| V15 | Regard ouvert par Fichiers (n° 159) | Espace sur un fichier, puis F (plein écran) et G (planche) ; choisir un autre fichier dans Fichiers | Plein écran sans bandeau ni barre ; Regard suit la sélection et se ferme avec son onglet |
| V16 | Bac à sable de l'aperçu bureautique (n° 160) | `systemd-run --user --scope --quiet --collect --property=MemoryMax=1610612736 --property=MemorySwapMax=0 --property=TasksMax=96 -- bwrap --unshare-user --unshare-net --ro-bind / / true; echo $?`, puis Espace sur un .docx | La commande écrit 0 ; le document s'affiche |
| V17 | Fenêtres retrouvées (n° 162, n° 163) | Deux fenêtres, trois onglets ; se déconnecter, revenir, ouvrir Fichiers. Puis « Afficher dans le dossier » d'un navigateur, Fichiers caché par une autre fenêtre | Tout revient ; la fenêtre de Fichiers passe devant ; `pgrep -xc grassfield-file` écrit 1 (le nom est coupé à 15 lettres) |
| V18 | Réglages et corbeille (n° 164, n° 165) | Fichier › Réglages… dans la barre des menus ; une clé qui a sa propre corbeille, avec un élément de plus de 30 jours | La fenêtre s'ouvre au bon endroit ; Fichiers dit combien d'éléments, et demande avant de supprimer |
| V19 | Fiche et commentaires (n° 166 à n° 168) | Une photo de téléphone (HEIC), un fichier RAW, un film ; Ctrl+Alt+I, puis taper dans la liste | L'appareil, la date et la durée sont là ; la fiche suit la sélection et rend le clavier à la liste |
| V20 | Actions rapides (n° 169 à n° 171) | Fichier › Actions rapides dans la barre des menus ; convertir une photo HEIC, puis une photo d'une clé FAT ou exFAT ; « Annoter une copie » | Les copies sont là, Ctrl+Z les retire ; l'éditeur de Capture s'ouvre sur la copie |
| V21 | Lecteur d'écran, lignes E2.6 à E3.9 | Orca allumé : champ de commentaire et nom de la fiche, séparateurs de largeur, deux onglets face à face, bilan d'un transfert, liste de renommage, contenu d'une archive dans Regard, feuille « Compresser sous… », signes de Git, lignes de la comparaison et des doublons, feuille « Devenir propriétaire » | Chaque contrôle dit son nom et son état ; les lignes disent ce qui va leur arriver |
| V22 | Deux dossiers et transferts (n° 174 à n° 177) | F3, puis Maj+F5 (copier) et Maj+F6 (déplacer), aussi sur un clavier à touche Fn ; tirer un fichier d'un dossier à l'autre ; une grosse copie : Pause et Reprendre depuis « En cours » du shell | La copie s'arrête, repart, et le bilan dit ce qui a manqué |
| V23 | Actions de la personne (n° 179) | `mkdir -p ~/.local/share/grassfield/actions && printf "#!/bin/sh\nsleep 30; echo fini; exit 3\n" > ~/.local/share/grassfield/actions/Essai && chmod +x ~/.local/share/grassfield/actions/Essai`, puis Actions rapides › Essai sur un fichier, et Arrêter | Une question la première fois ; Arrêter arrête aussi `sleep` (`pgrep -a sleep`) ; sans arrêt, Fichiers montre « fini » et dit que l'action a échoué |
| V24 | Serveurs (n° 184) | `sftp://` et `smb://` dans Aller au dossier ; Espace sur une photo et un PDF ; couper le réseau pendant une copie | Regard montre le fichier ; la coupure se dit, et Fichiers répond toujours |
| V25 | Téléphones (n° 185) | Un Android et un iPhone (`sudo pacman -S --needed usbmuxd`, facultatif, n° 186) : brancher verrouillé, autoriser, copier dans les deux sens, débrancher pendant l'affichage | Le téléphone est dans la barre latérale sous son nom ; verrouillé, Fichiers dit quoi faire ; débranché, il le dit |
| V26 | Comparer, synchroniser, doublons (n° 188 à n° 190) | Deux dossiers face à face, l'un sur un partage SMB, puis Affichage › Comparer les dossiers…, puis « Mettre les deux à jour » ; comparer à nouveau | Plus aucune différence ; si le serveur ne garde pas les dates, la seconde comparaison le montre |
| V27 | Git (n° 187) | Un vrai projet avec Git LFS ou un gros historique, ouvert dans Fichiers, puis `git commit` dans un terminal | Les signes suivent sans ralentir la liste |
| V28 | Devenir propriétaire (n° 191, après la revue R12) | `mkdir -p ~/Essai/Dossier && echo a > ~/Essai/Dossier/a.txt && sudo touch ~/Essai/note.txt && sudo chown -R root:root ~/Essai/Dossier`, puis afficher la fiche de `note.txt` et de `Dossier` › « Devenir propriétaire… » ; le dossier une fois avec « Et tout ce qu'il contient » ; une fois en refermant la question du système. Après : `ls -lR ~/Essai` | La question vient du prompteur de Grassfield ; la fiche montre le nouveau propriétaire ; question refermée, rien ne change et la fiche le dit |

## 10. Documentation à corriger

| Id | Où | Problème | Corrigé dans |
|---|---|---|---|
| D1 | `docs/specs/files.md:532-540` et `:676` | Le but écrit est « the macOS 27 Finder on Linux […] no visible difference on a careful look », et « macOS model first » : aboli par l'ADR-0068. Les deux specs s'ouvrent encore sur « macOS reference behavior » (`files.md:10`, `preview.md:10`) | E0.2 |
| D2 | `docs/specs/files.md:495-497` et `:665` | Les applications de terminal « fail to open », puis « done » | E0.2 |
| D3 | `docs/specs/files.md:491-493` et `:666`, contre `:498` et `:641` | Choisir une application : « a notice until… », puis « done » | E0.2 |
| D4 | `docs/specs/files.md:285` et `:626`, contre `:757` | « No Cut for files », alors que la décision F-18 a ajouté Couper | E0.2 |
| D5 | `docs/specs/files.md:478`, contre `docs/specs/dock.md:135` | La date d'ajout n'existerait pas sous Linux, alors que le Dock la calcule | E0.2 |
| D6 | `docs/compat.md:80-82` | Omarchy 4.6 est connu pour l'écran de connexion, pas pour Folio ni pour le montage des disques | E0.2 |
| D7 | `packaging/arch/PKGBUILD:298-299` | `kio-extras` fournirait les vignettes PDF et vidéo | E1.9 |
| D8 | `packaging/systemd/grassfield-automount.service:4-5` | « Omarchy's session starts udiskie » : plus depuis la 4.6.3 | E1.4 |

## Annexe A. Le banc d'essai, sans Hyprland ni carte graphique

Il compile Fichiers et la Visionneuse, lance leurs tests et les montre à l'écran dans un conteneur Linux ordinaire. Il
ne remplace ni la session imbriquée ni une vraie machine. Il faut être root et avoir `zstd` ; compter 6 Go de disque.

```sh
# 1. La racine Arch, dans un dossier de travail hors du dépôt.
B=$PWD/banc; mkdir -p "$B/work"; cd "$B"
M=https://geo.mirror.pkgbuild.com/iso/latest
curl -fO $M/archlinux-bootstrap-x86_64.tar.zst; curl -fO $M/sha256sums.txt
grep ' archlinux-bootstrap-x86_64.tar.zst$' sha256sums.txt | sha256sum -c
tar --zstd -xpf archlinux-bootstrap-x86_64.tar.zst --numeric-owner        # donne root.x86_64/

# 2. dans-arch [-u UTILISATEUR] COMMANDE : tout ce qui est monté disparaît avec la commande.
cat > dans-arch <<'FIN'
#!/usr/bin/env bash
set -euo pipefail
export B=$(cd "$(dirname "$0")" && pwd) U=root; [[ ${1:-} == -u ]] && { U=$2; shift 2; }
exec unshare --mount --pid --fork --kill-child -- bash -c '
  set -e; R=$B/root.x86_64; mount --make-rprivate /; mount --bind "$R" "$R"
  mount -t proc proc "$R/proc"; mount --rbind /sys "$R/sys"; mount --rbind /dev "$R/dev"
  mount -t tmpfs -o mode=1777 tmpfs "$R/tmp"; mount -t tmpfs -o mode=755 tmpfs "$R/run"
  mkdir -p "$R/work"; mount --bind "$B/work" "$R/work"; H=/root; [ "$U" = root ] || H=/home/$U
  exec chroot --userspec="$U" "$R" /usr/bin/env -i HOME=$H USER=$U PATH=/usr/local/bin:/usr/bin:/usr/lib/qt6/bin \
    LANG=en_US.UTF-8 TERM=dumb https_proxy="${HTTPS_PROXY:-}" no_proxy=localhost,127.0.0.1 "$@"' dans-arch "$@"
FIN
chmod +x dans-arch
```

```sh
# 3. En root dans la racine. Derrière un proxy qui déchiffre le HTTPS, copier d'abord son certificat dans work/proxy-ca.crt.
cat > work/prepare.sh <<'FIN'
set -euo pipefail
echo 'Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch' > /etc/pacman.d/mirrorlist
sed -i 's/^CheckSpace/#CheckSpace/; /^\[options\]/a DisableSandbox' /etc/pacman.conf
[ ! -f /work/proxy-ca.crt ] || { cp /work/proxy-ca.crt /etc/ca-certificates/trust-source/anchors/; update-ca-trust; }
pacman-key --init; pacman-key --populate archlinux
pacman -Syu --noconfirm --needed base-devel git python cmake ninja extra-cmake-modules gtest just jq dbus \
  qt6-{base,declarative,svg,wayland,imageformats,multimedia,webengine,tools} kio kio-extras kservice solid \
  kwindowsystem kcoreaddons kded kimageformats breeze-icons ttf-dejavu inter-font noto-fonts noto-fonts-emoji \
  libarchive plocate attr wayland-protocols xorg-server-xvfb openbox xdotool imagemagick papers ffmpegthumbnailer
sed -i 's/^#\(en_US.UTF-8\|fr_FR.UTF-8\)/\1/' /etc/locale.gen; locale-gen
useradd -m -u 1500 builder
FIN
./dans-arch bash /work/prepare.sh
git clone --no-hardlinks "$DEPOT" work/gf; chown -R 1500:1500 work/gf        # DEPOT : le dossier du dépôt
```

`localsearch` n'est pas dans la liste, comme sur une machine Omarchy. L'ajouter change le résultat des recherches :
essayer les deux cas. La suite se lance sous l'utilisateur, avec `./dans-arch -u builder bash` :

```sh
cd /work/gf; umask 022; export GRASSFIELD_TEST_TMP=$PWD/.dev/test-tmp; mkdir -p "$GRASSFIELD_TEST_TMP"
apps/files/build-direct.sh; apps/files/build-direct.sh --tests; apps/preview/build-direct.sh --tests; apps/preview/build-direct.sh
dbus-run-session -- env QT_QPA_PLATFORM=offscreen .dev/build/files-unit-tests --gtest_brief=1       # et files-kio-tests, preview-unit-tests
QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH=$PWD/ui:$PWD/.dev/build/qml \
  /usr/lib/qt6/bin/qmltestrunner -import ui -input tests/unit/tst_filesbrowser.qml                  # un fichier à la fois, 4 en parallèle

# À l'écran : un serveur X et un bus privés, un dossier personnel jetable.
export DISPLAY=:60 XDG_RUNTIME_DIR=/tmp/rt HOME=/tmp/essai; mkdir -p -m 700 $XDG_RUNTIME_DIR $HOME
Xvfb :60 -screen 0 1440x900x24 -nolisten tcp & sleep 1
export QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 QSG_RENDER_LOOP=basic QML_IMPORT_PATH=$PWD/ui:$PWD/.dev/build/qml PATH=$PWD/.dev/build:$PATH
dbus-run-session -- bash -c 'openbox & grassfield-files "$HOME" & sleep 3; xdotool key ctrl+f; sleep 1; import -window root .dev/ecran.png'
```

Pour le choix du service D-Bus (E1.2) : `dbus-broker-launch --scope user` démarre avec
`systemd-socket-activate -l PRISE`. Il lui faut un `/etc/machine-id` valide, une prise `/run/systemd/journal/socket` lue
en continu, et un faux `org.freedesktop.systemd1` qui répond à `LoadUnit` et note l'`ExecStart` demandé à
`StartTransientUnit`.

## Annexe B. Sources

- **Apple** (documentation) : [vues et dossiers](https://support.apple.com/guide/mac-help/mchldaafb302), [Coup
  d'œil](https://support.apple.com/guide/mac-help/view-and-edit-files-with-quick-look-mh14119/mac), [volet
  d'aperçu](https://support.apple.com/guide/mac-help/use-the-preview-pane-in-the-finder-on-mac-mchl1e4644c2/mac),
  [réglages](https://support.apple.com/guide/mac-help/mchlp2803/mac),
  [informations](https://support.apple.com/guide/mac-help/mchlp1774/mac),
  [renommage](https://support.apple.com/guide/mac-help/rename-files-folders-and-disks-on-mac-mchlp1144/mac),
  [raccourcis](https://support.apple.com/en-us/102650).
- **macOS 27.3** :
  [9to5Mac](https://9to5mac.com/2026/11/27/macos-27-3-adds-three-new-features-to-your-mac-heres-whats-coming/).
- **KDE** : [Gear 26.12](https://kde.org/announcements/gear/26.12.0/), [Dolphin](https://apps.kde.org/dolphin/).
- **GNOME 51** : [OMG! Ubuntu](https://www.omgubuntu.co.uk/2026/09/gnome-51-released).
- **Directory Opus** : [site](https://www.gpsoft.com.au/). **ForkLift** : [manuel](https://binarynights.com/manual).
- **Omarchy** : paquets `omarchy` et `omarchy-settings` 4.6.3-1, `folio` 0.8.7-1
  (`https://pkgs.omarchy.org/stable/x86_64/`, sommes vérifiées) ; l'aide et les textes d'interface de Folio viennent de
  son paquet.
