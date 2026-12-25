# Audit de l'aperçu de Grassfield 1.0.0-rc14 : Regard, Visionneuse et vignettes

| | |
|---|---|
| **Date** | 25 décembre 2026 |
| **Version auditée** | `1.0.0-rc14`, branche principale à `219f8fef` |
| **Demande** | Dire si l'aperçu est au niveau du premier 1 % mondial, ce qu'il faut pour lire presque tous les formats, et pour bien mettre en forme les formats courants. |
| **Référentiel** | `docs/cahier-des-charges.md` v2.0, ADR-0068, `docs/design-system.md`, `docs/specs/preview.md`, `docs/specs/files.md`, `CLAUDE.md` |
| **Langue** | Français, comme les audits du 9 et du 12 décembre : document de travail pour le propriétaire. |
| **Statut** | Constat et feuille de route. Rien n'est corrigé ici. |
| **Sécurité** | Hors de ce document : elle suit la voie de `SECURITY.md`. |

---

## 1. Verdict

**Non, pas encore.** Regard est rapide et propre sur ce qu'il sait ouvrir. Mais il ouvre trop peu de formats, il met peu
en forme ce qu'il ouvre, et trois défauts se voient dès les premières minutes.

- **Formats** : sur 170 formats essayés (hors texte et code), **68 s'affichent, 19 montrent leur source brute, 83 sont
  refusés**. Tout ce qui s'affiche est une image, un PDF, un son ou une vidéo. Bureautique, livres, pages web, archives,
  polices, 3D, messages : aucun.
- **Défauts prouvés** : le clavier ne fait pas défiler un texte ni un PDF avant un premier clic (D1) ; le texte d'un PDF
  ne peut être ni sélectionné ni copié (D2) ; un petit fichier à très longue ligne fige l'app 30 secondes et plus (D3).
- **Repère** : GNOME Sushi, que la base d'Omarchy 4.0.6 et 4.5.0 installe, affiche déjà les documents Office, le HTML,
  les polices et le code coloré.

| Axe | Au niveau du premier 1 % ? | Preuve |
|---|---|---|
| Vitesse d'ouverture | **Oui**, sauf D3 | première image en 200 à 240 ms, fichier suivant en 57 à 113 ms, 0,6 s pour une photo de 54 Mpx (rendu logiciel) |
| Audio et vidéo : formats lus | **Oui** | 29 conteneurs sur 31, codecs récents compris (HEVC, AV1, ProRes, 10 bits) |
| Images : formats lus | **Presque** | 38 formats sur 55 ; manquent HEIC sur Omarchy 4.6.3 (C1) et les images de plus de 67 Mpx (D5) |
| PDF | **Non** | rendu net, mais ni copie, ni mot de passe, ni sommaire (D2, C6) |
| Documents, livres, archives, polices | **Non** | 0 format sur 54 (C3 à C5) |
| Mise en forme | **Non** | code sans couleur, CSV et JSON bruts, Markdown partiel, couleurs des photos fausses (F1 à F9) |
| Clavier et gestes | **Non** | D1, D2, I1 |
| Intégration (Fichiers, Recherche, vignettes) | **Non** | I1 à I6 |

Le chemin est court pour une grande part : la plupart des briques sont **déjà installées** sur la machine et l'aperçu ne
s'en sert pas (§ 6).

## 2. Méthode et limites

- **Le vrai binaire a tourné.** `grassfield-preview` compilé depuis la version auditée, dans des conteneurs Arch, sous
  un compositeur sans écran (sway, 1920 × 1080 et 1366 × 768, rendu logiciel), avec des frappes et des clics envoyés par
  Wayland et des captures en clair, en sombre et en français.
- **Corpus** : 369 fichiers, 234 types MIME (fichiers fabriqués avec les outils courants et fichiers d'essai publics).
  « Affiché » veut dire que l'app a ouvert le fichier et rendu son contenu ; « source brute », qu'elle en montre le
  code.
- **Trois configurations**, reconstituées à partir des dépendances que chaque installation tire :
  - **officielle, Omarchy 4.6.3** : les paquets de l'installateur, Store compris. C'est la référence de ce document ;
  - **officielle, Omarchy 4.0.6 et 4.5.0** : la même, plus `libheif` (tirée par `imv` et `nautilus`) ;
  - **sans le Store** (compilation du `README.md`) : sans `kimageformats`.
- **Les verdicts par axe sont un jugement**, tiré de ces mesures et de la documentation des autres outils. Leur vitesse
  n'a pas été mesurée.
- **Niveaux de confiance** : **Certain** (mesuré ou prouvé en exécutant), **Probable** (lu dans le code), **À vérifier**
  (demande une vraie session Hyprland).
- Ce que l'audit n'a pas couvert est au § 8.

## 3. Ce que l'aperçu lit aujourd'hui

### 3.1 Par famille (installation officielle, Omarchy 4.6.3)

| Famille | Essayés | Affichés | Source brute | Refusés | Ce qui manque |
|---|---:|---:|---:|---:|---|
| Images courantes (PNG, JPEG, GIF, WebP, TIFF, SVG…) | 15 | 15 | 0 | 0 | les très grandes (D5) |
| Images récentes (AVIF, JPEG XL, JPEG 2000, EXR, HDR, DDS, QOI…) | 10 | 8 | 0 | 2 | **HEIC**, TGA |
| Images de métier et anciennes (PSD, ICNS, PCX, SGI…) | 24 | 9 | 0 | 15 | WMF, EMF, DjVu, DPX, PICT, FITS… |
| Photos RAW (CR3, RAF, RW2, ARW, NEF, DNG) | 6 | 6 | 0 | 0 | la vitesse : 1,8 à 4,1 s (C7) |
| PDF | 1 | 1 | 0 | 0 | mot de passe, copie, sommaire |
| Vidéo | 13 | 12 | 0 | 1 | MXF (D8) |
| Audio | 18 | 17 | 0 | 1 | CAF (D8) |
| Bureautique (Word, Excel, PowerPoint, OpenDocument, iWork…) | 26 | **0** | 2 | 24 | tout |
| Livres et pages web (EPUB, HTML, notebooks…) | 9 | **0** | 3 | 6 | tout |
| Archives et images disque | 16 | **0** | 0 | 16 | tout |
| Polices | 3 | **0** | 0 | 3 | tout |
| 3D et CAO | 14 | **0** | 5 | 9 | tout |
| Messages, agenda, contacts | 7 | **0** | 5 | 2 | tout |
| Données (CSV, JSON, SQLite…) | 8 | **0** | 4 | 4 | tout |
| **Total** | **170** | **68** | **19** | **83** | |

S'y ajoutent une centaine de types de code et de texte, tous montrés en texte simple, et le Markdown, rendu en partie
(F4).

### 3.2 D'où viennent les décodeurs

La couverture dépend de paquets que l'aperçu ne demande pas :

- **23 des 68 formats viennent du Store.** `kimageformats` est une dépendance de `grassfield-store`
  (`packaging/arch/PKGBUILD:654`), pour ses icônes JPEG XL. `grassfield-desktop` ne la cite qu'en option, « as
  wallpapers » (`:326`). Sans le Store, il reste 45 formats : plus de PSD, d'AVIF ni de JPEG XL, et plus aucun RAW en
  vraie taille.
- **AVIF ne tient que par hasard** : `libavif` arrive par `aether`, un outil d'Omarchy.
- **HEIC a disparu avec Omarchy 4.6.3** : `libheif` venait de `imv` et de `nautilus`, retirés de la base.

## 4. Constats

### 4.1 Défauts

| Constat | Preuve | Confiance |
|---|---|---|
| **D1. Le clavier est mort avant un clic.** Dans Regard et dans la Visionneuse, Page suivante et les flèches ne font pas défiler un texte, un Markdown ni un PDF ; après un clic, si. | Le contenu ne reçoit jamais le focus : `Content.qml:6` est un `Item`, son `Loader` (`:83-89`) et le `Content` de Regard (`Glance.qml:305-319`) n'ont pas `focus: true`. Sur une copie corrigée, le texte défile et Espace ferme toujours ; le PDF demande une étape de plus. | Certain |
| **D2. Le texte d'un PDF ne se sélectionne pas, donc ne se copie pas.** Glisser déplace la page. | `PdfView.qml:80` : `PdfMultiPageView` de Qt prend le glissement pour sa propre liste. Presse-papiers inchangé après glisser puis Ctrl+C. | Certain |
| **D3. Un fichier à très longue ligne fige l'app.** Un dump SQL de 64 Ko : 33 s sans fenêtre ; un JSON de 100 Ko sur une ligne : plus de 50 s, un cœur à 100 %. Chaque appui de plus sur Espace lance un processus de plus (`filesapp.cpp:1900`). | Au-delà de 64 K caractères le texte est coupé en pièces (`TextView.qml:228-247`), jamais au milieu d'une ligne (`previewlogic.cpp:578-595`). Qt met la pièce en page dès sa création (pile : `QQuickTextEdit::componentComplete`, puis `QTextLine::layout_helper`), avant d'en connaître la largeur ; la même ligne prend 25 s avec la coupure aux mots, 61 ms sans. **Correction prouvée** sur une copie : texte donné après la création, et `WrapAnywhere` au-delà de 10 000 caractères par ligne. 64 Ko : 0,26 s ; 300 Ko : 0,6 s ; 1 Mo : 4 s. | Certain |
| **D4. Seul l'UTF-8 est lu.** Sur 17 encodages essayés : 12 textes abîmés (Windows-1252, Latin-1, cyrillique, japonais, chinois, coréen…), 3 refusés comme « pas du texte » (UTF-16, UTF-32). | `previewapp.cpp:538-542` (`looksBinary`, puis `QString::fromUtf8` sans détection) | Certain |
| **D5. Les grands fichiers sont refusés au lieu d'être réduits.** Un texte de plus de 2 Mio ; une image de plus de 67 Mpx ou de 16 384 px de côté (essayé : JPEG de 108 Mpx, panorama de 20 000 px). | `previewlogic.h:20-23`, `previewapp.cpp:507-511` et `:523-526` | Certain |
| **D6. Un fichier non pris en charge mène à une impasse.** Le nom, une phrase, et « Ouvrir avec la Visionneuse », qui affiche le même refus. Ni icône, ni type, ni taille, ni date, ni l'app qui sait l'ouvrir. | `previewapp.cpp:570`, `Glance.qml:287-302` | Certain |
| **D7. La fenêtre garde la taille du premier fichier.** Un PDF ouvert après un son est rogné ; une vidéo verticale est posée dans un cadre horizontal. | `Glance.qml:20-25` et `:51-53` ; limite déjà écrite dans la spec | Certain |
| **D8. Petits défauts.** MXF et CAF sont refusés alors que QtMultimedia les lit ; un fichier Microsoft Project (`.mpp`) est pris pour un son ; un PNG animé reste fixe ; deux heures s'affichent « 123:20 ». | `previewlogic.cpp:140-161`, `MediaView.qml:55-59` | Certain |

### 4.2 Mise en forme

| Constat | Preuve | Confiance |
|---|---|---|
| **F1. Le code n'a ni couleurs, ni numéros de ligne, ni recherche.** Les vignettes de Fichiers, elles, sont colorées. | `TextView.qml:39` (`canSearch: false`) et `:139-158` | Certain |
| **F2. JSON et XML ne sont pas indentés** : un bloc continu, coupé au milieu des mots. | capture ; `TextView.qml:151` | Certain |
| **F3. Un CSV est une suite de lignes brutes**, sans colonnes. | capture | Certain |
| **F4. Le Markdown est rendu en partie.** Deux blocs de code voisins fusionnent, sans marge ni couleurs ; première cellule d'en-tête maigre ; balises HTML affichées (`<kbd>`, `<details>`, `<p align>`) ; alertes, notes de bas de page et formules en texte ; pas de barre de citation. | captures clair et sombre ; `previewlogic.cpp:216-219` | Certain |
| **F5. RTF, HTML, FB2, notebooks, courriels, agendas et contacts montrent leur source.** | § 3.1 | Certain |
| **F6. Les couleurs des photos sont fausses hors sRGB.** Une même couleur enregistrée en sRGB, Display P3, Adobe RGB et ProPhoto s'affiche de quatre façons : (206, 89, 57), (189, 97, 66), (181, 89, 66), (140, 89, 49). Les photos d'iPhone sont en Display P3. | aucune conversion dans `previewapp.cpp:828-906` | Certain |
| **F7. Des SVG courants sont mal dessinés.** Sur 14 fichiers, QtSvg se trompe sur 8 points (découpe, ombre portée, `hsl()`, symboles…) ; librsvg, déjà une dépendance, sur 3. | planche comparative | Certain |
| **F8. Un son n'affiche que son nom et sa taille.** Qt en lit pourtant le titre et la pochette. | `MediaView.qml:91-103` | Certain |
| **F9. Lecteur minimal** : ni volume, ni vitesse, ni sous-titres, ni plein écran. | `MediaView.qml:105-172` ; plein écran réservé au diaporama (`Viewer.qml:133-143`) | Certain |

### 4.3 Couverture

| Constat | Preuve | Confiance |
|---|---|---|
| **C1. HEIC, le format des photos d'iPhone, est refusé sur Omarchy 4.6.3.** La Visionneuse se déclare pourtant pour lui et en devient l'app par défaut. | `org.grassfield.Preview.desktop:13`, `applicationslogic.cpp:820-834` ; avec `libheif` (3,7 Mo avec sa dépendance), les deux HEIC essayés s'ouvrent | Certain |
| **C2. Les décodeurs d'images ne sont pas déclarés par le paquet qui en a besoin** (§ 3.2). La CI installe `kimageformats` elle-même : elle ne voit pas la différence. | `PKGBUILD:326` et `:654`, `scripts/gates/ci.sh:70` | Certain |
| **C3. Aucun document bureautique**, alors qu'Omarchy installe LibreOffice. | § 3.1 | Certain |
| **C4. Aucune page web, aucun livre, aucun notebook**, alors que `qt6-webengine` est une dépendance. | § 3.1 | Certain |
| **C5. Ni archives, ni dossiers, ni polices, ni bases de données.** Espace sur un dossier ne fait rien. | § 3.1 ; `filesapp.cpp:1880-1889` | Certain |
| **C6. Un PDF protégé ne peut pas être ouvert** : un message, pas de champ. | `PdfView.qml:144-150` ; `PdfDocument.password` existe | Certain |
| **C7. Les RAW s'ouvrent lentement** : le fichier entier est développé (1,8 à 4,1 s), alors que l'aperçu JPEG qu'il contient se lit en 15 à 35 ms. | mesures | Certain |

### 4.4 Intégration

| Constat | Preuve | Confiance |
|---|---|---|
| **I1. Regard ne suit pas Fichiers.** Il part avec une liste figée de 50 fichiers au plus. Les flèches n'y déplacent pas la sélection de Fichiers, haut et bas ne font rien, Entrée non plus. | `filesapp.cpp:1880-1902`, `Glance.qml:138-178` | Certain |
| **I2. La Recherche n'a pas de Regard** sur un résultat fichier. | `Search.qml:713` et `:877` (le panneau d'aperçu ne sert qu'au presse-papiers) | Probable |
| **I3. Des vignettes manquent dans Fichiers** : Word, Excel, OpenDocument, EPUB, pochettes, HEIC, RAW Canon, Fujifilm, Panasonic et Sony, polices, archives. | 12 échecs et 5 types ignorés sur 27 fichiers courants ; les pochettes demandent `taglib`, absente | Certain |
| **I4. La galerie et le volet montrent une vignette fixe** : ni pages, ni lecture, ni données EXIF, d'album ou de durée. | `GalleryView.qml:208`, `PreviewPane.qml:345-349` | Probable |
| **I5. Bureau et piles du Dock** : vignettes pour huit extensions d'images et six types. | `IconsLogic.js:569`, `Stacks.js:244` | Probable |
| **I6. Regard n'a ni plein écran, ni planche d'index**, ni action sur le fichier (mettre à la corbeille, partager). | `Glance.qml:138-178` | Certain |

### 4.5 Textes à corriger

- `docs/specs/preview.md:287-288` dit que le texte d'un PDF se sélectionne : c'est faux (D2).
- `docs/specs/files.md:463` et `packaging/arch/PKGBUILD:298` disent que `kio-extras` apporte les vignettes PDF et
  vidéo : elles viennent de `papers` (ou `evince`) et de `ffmpegthumbnailer`, que la base d'Omarchy installe.
- `docs/specs/preview.md:28` compte l'impression parmi les non-objectifs : elle existe (P14).

### 4.6 Ce qui est déjà bon

La vitesse ; la netteté des PDF ; la largeur des formats audio et vidéo ; la lecture du texte et des QR codes dans les
images ; des messages d'erreur écrits ; aucune image distante chargée depuis un Markdown ; une mise en page qui tient en
français et en 1366 × 768, en clair comme en sombre.

## 5. Comparaison

« — » : non vérifié. Sources au § 9.

| Capacité | Grassfield | Sushi 51.3 | macOS 27 | PowerToys Peek | QuickLook (Windows) |
|---|---|---|---|---|---|
| Word, Excel, PowerPoint | non | oui (LibreOffice) | oui | oui | oui, par un gestionnaire Windows |
| HEIC | selon Omarchy (C1) | oui, avec `libheif` | oui | — | oui |
| RAW | oui, lent | — | oui, 20 marques | — | oui |
| Code coloré | non | oui, numéros de ligne | — | oui | oui |
| Markdown rendu | en partie | non | oui (27.3) | oui | oui |
| HTML rendu | non | oui | — | oui | oui |
| Contenu d'une archive | non | non | par extension tierce | oui | oui |
| Dossier | rien | nombre et taille | contenu par extension tierce | nombre et taille | nombre et taille |
| Polices | non | oui | — | — | oui |
| 3D | non | non | oui | — | oui |
| SQLite | non | non | — | oui | oui |
| Flèches liées au gestionnaire de fichiers | non | oui | — | dossier entier | — |
| Repli avec les informations du fichier | non | oui | — | oui | oui |

Aucun de ces outils n'est premier partout : macOS lit d'origine les documents et la 3D, mais laisse les archives aux
extensions ; QuickLook pour Windows a la liste la plus longue. **Avec les lots 1 à 6 ci-dessous, Regard couvrirait tout
ce tableau sauf la 3D.**

## 6. Ce qu'il faut

### 6.1 Les briques

| Brique | Donne | Déjà installée ? | Mesure |
|---|---|---|---|
| KSyntaxHighlighting (MIT) | 468 langages colorés | oui | 278 Ko de JavaScript en 156 ms |
| md4c 0.6 (MIT) | Markdown de GitHub, alertes, notes | oui | `README` d'essai bien rendu dans une vue web, en 425 ms |
| KEncodingProber (KF6Codecs) | l'encodage d'un texte | oui | juste sur 14 des 17 essayés, presque sur Latin-9 ; faux sur DOS 850 et Mac Roman |
| glycin 2.2 | HEIC, AVIF, JPEG XL, EXR, TGA, PNG animé, JPEG de 108 Mpx, chacun dans son bac à sable | oui | HEIC de 12 Mpx : 0,53 s ; JPEG de 108 Mpx : 1,1 s |
| `libheif` | HEIC (et AVIF pour glycin) | **non sur 4.6.3** | 3,7 Mo |
| bubblewrap | isolement d'un décodeur ou d'un convertisseur | oui, dépendance | 5 à 6 ms |
| LibreOffice | 17 formats bureautiques, plus DXF, EMF et WMF | oui, base d'Omarchy | petit fichier : 0,6 à 0,8 s ; 3 premières pages d'un document de 146 : 1,2 s, tout : 5,6 s |
| Qt WebEngine | HTML, puis EPUB et notebooks | oui, dépendance | 0,54 s, 386 Mo, sans script ni réseau |
| libarchive | contenu de 14 types d'archives | oui | 10 ms |
| QtPdf (`PdfSelection`, `PdfBookmarkModel`, `password`) | copie, sommaire, mot de passe | oui, dépendance | essai concluant sur une page |

Une brique utilisée directement doit être déclarée comme dépendance, même si un autre paquet l'installe déjà.

### 6.2 Projection

| Après | Formats affichés sur 170 | Ce qui s'ajoute |
|---|---:|---|
| aujourd'hui | 68 | |
| lot 1 | 71 | HEIC, MXF, CAF |
| lot 2 | 74 | CSV, TSV, JSON |
| lot 3 | 75 | TGA ; surtout la vitesse, les grandes images et l'isolement |
| lot 4 | 100 | 18 formats bureautiques, DXF, EMF, WMF, HTML, EPUB, FB2, notebooks |
| lot 5 | 124 | 14 archives, 3 polices, SQLite, plist, courriels, agendas, contacts |
| lot 7 (option) | 134 | 10 formats 3D |

Mesuré pour les images, LibreOffice, HTML, les archives et les polices ; **estimé** pour EPUB, FB2, les notebooks,
SQLite, les messages et la 3D. Resteraient surtout des formats rares ou fermés (OneNote, Publisher, Visio, Access,
Outlook, DWG).

### 6.3 Lots

Taille : **S** (quelques fichiers), **M** (un composant ou un module), **L** (plusieurs modules, avec un ADR).

**Lot 1. Réparer** (une seule dépendance nouvelle, `libheif`)

| Constat | Correction | Fichiers | Tests | Taille |
|---|---|---|---|---|
| D1 | `Content` devient un `FocusScope` ; `focus: true` sur son `Loader` et sur le `Content` de Regard ; le focus va à la page pour un PDF. | `Content.qml`, `Glance.qml`, `PdfView.qml` | `tst_previewglance`, `tst_previewviewer` : Page suivante sans clic | S |
| D2, C6 | Une vue de pages à nous sur les types publics de QtPdf (`PdfPageImage`, `PdfSelection`, `PdfSearchModel`, `PdfLinkModel`, `PdfBookmarkModel`) : sélection, copie, clavier, mot de passe, sommaire. | `PdfView.qml`, un composant de page | sélection puis copie, mot de passe juste et faux | M |
| D3 | Le texte d'une pièce donné après sa création ; `WrapAnywhere` pour une ligne de plus de 10 000 caractères ; une pièce coupée même dans une ligne. | `TextView.qml`, `previewlogic.cpp` | une ligne de 64 Ko et de 1 Mo sous un délai fixé | S |
| D4 | Marque d'ordre des octets d'abord, puis `KEncodingProber`, puis UTF-8. | `previewapp.cpp`, `previewlogic.cpp` | un fichier par encodage | S |
| D5 | Les 2 premiers Mio d'un long texte, avec une ligne qui le dit ; une grande image décodée réduite. | `previewapp.cpp`, `previewlogic.h` | texte de 5 Mo, JPEG de 108 Mpx | M |
| D6 | Une fiche : icône, type, taille, date, « Ouvrir avec » l'app par défaut, par le contrôle de Fichiers (`launchguard.cpp`), « Afficher dans Fichiers ». | `Message.qml`, `Glance.qml`, `previewapp.cpp` | `tst_previewglance` | S |
| D7, D8 | Fenêtre recalculée par fichier ; MXF et CAF classés ; `.mpp` écarté ; heures dans la durée. | `Glance.qml`, `previewlogic.cpp`, `MediaView.qml` | `tst_previewlogic`, `tst_previewglance` | S |
| C1 | `libheif` parmi les dépendances. | `PKGBUILD` | un HEIC dans les tests de l'app | S |
| § 4.5 | Les trois textes. | specs, `PKGBUILD` | — | S |

**Lot 2. Mettre en forme** (briques déjà installées)

| Constat | Correction | Fichiers | Tests | Taille |
|---|---|---|---|---|
| F1 | KSyntaxHighlighting avec un thème Grassfield fait des jetons ; numéros de ligne ; Ctrl+F dans le texte ; pas de retour à la ligne pour le code. | `TextView.qml`, `ui/tools/gen-tokens.py` | contraste A2 de chaque couleur, recherche | M |
| F2 | Un formateur qui n'ajoute que des blancs (`QJsonDocument` trie les clés : ne pas s'en servir) ; bouton Source. | `previewlogic.cpp` | ordre des clés, nombres longs, JSON invalide | S |
| F3 | Un tableau : séparateur détecté, en-tête fixe, nombres à droite, premières lignes seulement. | un composant `TableView` | CSV à virgules, points-virgules, guillemets | M |
| F4 | md4c à la place du lecteur de Qt, et un composant par bloc : code coloré, tableau, citation, alerte, note. Le texte riche de Qt ne suffit pas : essayé, il ne donne ni arrondi ni marge juste. | `previewlogic.cpp`, `TextView.qml` | `tst_previewmarkdown` étendu | M |
| F6 | Conversion vers l'espace de l'écran avec `QColorSpace`. | `previewapp.cpp` | quatre profils, une seule couleur | S |
| F7 | librsvg à la place de QtSvg, par le même chemin que les icônes du shell. | `previewapp.cpp` | les 14 fichiers | S |
| F8, F9 | Pochette, titre, artiste, album ; volume, vitesse, sous-titres, plein écran ; fenêtre au rapport de la vidéo. | `MediaView.qml`, `Glance.qml` | métadonnées, clavier | M |

**Lot 3. Décoder à part** (un ADR d'abord ; préalable à tout nouveau décodeur)

Un processus de décodage sous bubblewrap : pas de réseau, pas de dossier personnel, le fichier seul en lecture, mémoire
et temps limités. Chaque format ajouté élargit ce que l'app doit croire ; ce lot vient donc avant les documents.
Précédents : `apps/files/src/appicons.cpp:316` (`loadIsolated`) et `docs/specs/security-images.md` pour le shell.

| Constat | Correction | Tests | Taille |
|---|---|---|---|
| C2 | glycin pour les formats qu'il lit ; `kimageformats` dans le processus isolé pour PSD, ICNS, PCX et les autres. | le corpus d'images | L |
| C7 | L'aperçu JPEG du RAW d'abord, le développement complet au zoom. | cinq marques | S |
| I3 | Les vignettes de Fichiers par le même processus. | `tests/unit/files` | M |

**Lot 4. Documents et pages**

| Constat | Correction | Tests | Taille |
|---|---|---|---|
| C3 | LibreOffice vers PDF dans le bac à sable : les premières pages tout de suite, le reste ensuite, un cache par fichier. Écarter les formats qu'il convertit mal (Publisher, Visio, WordPerfect, Works, HWP). Sans LibreOffice, la fiche propose de l'installer. | un document par format, un fichier de 146 pages | L |
| C3 | iWork : Keynote et Numbers par LibreOffice ; Pages par l'aperçu PDF ou JPEG que le fichier contient. | fichiers anciens et récents | S |
| C4, F5 | HTML, EPUB, FB2 et notebooks dans une vue web sans script ni réseau. | aucune requête sortante | M |

**Lot 5. Conteneurs et petits formats** (C5, F5) : contenu des archives sans rien extraire ; dossier (nombre, taille) ; planche
de police (Qt charge TTF, WOFF et WOFF2 directement, vérifié) ; tables SQLite en lecture seule ; fiches de courriel,
d'événement et de contact ; certificats. Taille : **M**, un format par pull request.

**Lot 6. Intégration** : Regard en une seule instance liée à Fichiers, dont les flèches déplacent la sélection dans les
quatre sens (I1, **M**) ; Regard depuis la Recherche (I2, **S**) ; mêmes vues dans la galerie et le volet, avec EXIF et
métadonnées (I4, **M**) ; plein écran, planche d'index, corbeille (I6, **M**) ; bureau et piles (I5, **S**).

**Lot 7. 3D** (option) : Qt Quick 3D et assimp, environ 31 Mo. Qt Quick 3D est sous GPLv3 ou licence commerciale : à
trancher avant tout code.

**Ordre conseillé** : 1, 2, 3, 4, 5, 6. Les lots 1 et 2 ne dépendent de rien et changent le plus l'impression au
quotidien.

### 6.4 Ce que d'autres chantiers font déjà

État au 25 décembre 2026, 9 h UTC. À relire avant chaque lot : ces branches avancent.

| Chantier | Ce qu'il touche ici | Partage proposé |
|---|---|---|
| Audit de Fichiers (PR n° 138), règles et décisions (PR n° 139) | R-6.13.5 et R-6.13.6 donnent à Regard ses premières règles. Son plan contient E1.3 (Regard sans impasse), E1.9 (dépendances des vignettes), E2.3 (Regard au complet), E3.5 (contenu des archives). | E1.3, E2.3 et la part « Regard » de E3.5 reviennent à ce chantier (D6, C3, C5, I1, I6). E1.9 reste à Fichiers. |
| Branche `claude/adoring-goldberg-mzvdoy` | Recherche dans un texte (Ctrl+F) et menu du texte, dans `TextView.qml`, `Content.qml` et `Viewer.qml`. | Partir de cette version pour F1 ; ne pas réécrire la recherche. |

## 7. Décisions du propriétaire

Deux sont déjà prises dans la PR n° 139 : LibreOffice pour les documents, dans un processus isolé et sans réseau (Q-69) ;
`kimageformats` comme dépendance ferme (Q-71), ce qui règle une partie de C2. Il en reste cinq. Elles prendront les
numéros libres au moment de les écrire : d'autres branches utilisent déjà Q-60 à Q-71, et les ADR 0078 à 0081.

| | Question | Recommandation |
|---|---|---|
| A | Quelle cible de couverture ? | Écrire la liste du § 6.2, jusqu'au lot 5, dans le cahier, comme règle vérifiable. |
| B | `libheif` comme dépendance ? | Oui, dès le lot 1. |
| C | Un processus de décodage isolé pour tous les formats, pas seulement les documents ? | Oui, avant tout nouveau décodeur. |
| D | Une vue web pour le HTML et les livres ? | Oui, sans script ni réseau, dans un processus à part. |
| E | La 3D ? | Plus tard, après l'examen des licences. |

## 8. Ce que l'audit n'a pas couvert

- Une vraie session Hyprland, un vrai processeur graphique, la Brume derrière Regard, un écran à 1,25, le HDR.
- Orca et l'usage complet au clavier : seuls le défilement, les flèches, Espace et Échap ont été essayés.
- Une vraie installation officielle : les configurations sont reconstituées à partir des dépendances.
- Les suites de tests du dépôt, qui n'ont pas été lancées.
- Le lancement de Sushi, dont seul le code a été lu, et des outils de Windows et de macOS, comparés par leur
  documentation.
- Les fichiers distants (SMB, SFTP), que Regard refuse par conception.

## 9. Sources

- GNOME Sushi 51.3 : code de son paquet Arch ; base d'Omarchy `install/omarchy-base.packages` (4.0.6 ligne 119, 4.5.0
  ligne 136, absent de 4.6.3) ; [OMG! Ubuntu](https://www.omgubuntu.co.uk/2026/09/gnome-sushi-gtk4-port).
- macOS 27 : [Quick Look, aide Mac](https://support.apple.com/guide/mac-help/mh14119/mac), [types pris en
  charge](https://developer.apple.com/documentation/quicklook/qlpreviewcontroller), [formats
  3D](https://support.apple.com/en-uz/guide/preview/prvwenxw4tm2/11.0/mac/27), [RAW](https://support.apple.com/127493),
  [HEIF](https://support.apple.com/116944), [Markdown dans
  27.3](https://9to5mac.com/2026/12/14/apple-releases-macos-27-3-golden-gate-heres-everything-new/) ; extensions
  tierces : [Folder Preview](https://apps.apple.com/app/folder-preview/id6698876601),
  [BetterZip](https://macitbetter.com/library/betterzip/docs/quick-look-extension/).
- Windows : [PowerToys Peek](https://learn.microsoft.com/en-us/windows/powertoys/peek),
  [QuickLook](https://github.com/QL-Win/QuickLook) et [ses
  formats](https://github.com/QL-Win/QuickLook/blob/master/SUPPORTED_FORMATS.md).
- [Licences de Qt Quick 3D](https://doc.qt.io/qt-6/qtquick3d-index.html).

## Annexe A. Les 170 formats essayés

Installation officielle, Omarchy 4.6.3. C'est la liste à rejouer pour mesurer un progrès.

| Famille | Affichés | Source brute | Refusés |
|---|---|---|---|
| Images courantes | png, jpg, gif, webp, bmp, tif, ico, cur, pbm, pgm, ppm, wbmp, xbm, xpm, svg | | |
| Images récentes | avif, jxl, jp2, j2k, exr, hdr, dds, qoi | | heic, tga |
| Images de métier et anciennes | psd, psb, pcx, icns, sgi, ras, pfm, farbfeld, eps | | dcx, dpx, cin, pict, xwd, miff, palm, pam, avs, fits, bpg, jb2, djvu, wmf, emf |
| Photos RAW | cr3, raf, rw2, arw, nef, dng | | |
| PDF | pdf | | |
| Vidéo | mp4, mov, mkv, webm, avi, ts, m2ts, mpg, ogv, wmv, flv, 3gp | | mxf |
| Audio | mp3, m4a, aac, flac, wav, ogg, opus, wma, aiff, au, ac3, amr, mka, mid, mp2, tta, wv | | caf |
| Bureautique | | rtf, fodt | doc, docx, dotx, odt, xls, xlsx, xlsb, ods, ppt, pptx, ppsx, odp, odg, pages, numbers, key, hwp, wpd, wps, pub, vsd, vsdx, one, mpp |
| Livres et pages web | | fb2, html, ipynb | epub, ibooks, xps, chm, mhtml, webarchive |
| Archives et images disque | | | zip, 7z, rar, cab, tar, tar.gz, tar.bz2, tar.xz, tar.zst, cpio, iso, dmg, jar, apk, cbz, txt.gz |
| Polices | | | ttf, woff, woff2 |
| 3D et CAO | | obj, ply, gltf, dae, x3d | stl, glb, 3mf, 3ds, fbx, e57, dwg, dxf, dwf |
| Messages, agenda, contacts | | eml, mbox, ics, vcs, vcf | msg, pst |
| Données | | csv, tsv, json, plist | sqlite, mdb, dbf, sas7bdat |

**Comment c'est mesuré.** Un petit programme, lié aux sources de l'app, appelle `PreviewApp::inspect()` puis
`PreviewImageProvider::requestImage()` pour une image, `QPdfDocument` pour un PDF, `QMediaPlayer` pour un média (une
première image décodée pour une vidéo, une piste reconnue pour un son). Un processus par fichier, quatre à la fois,
25 secondes au plus. Un format compte comme affiché dès qu'un de ses fichiers s'affiche. Le banc de l'annexe A de
l'audit de Fichiers (`docs/testing/files-audit-2026-12-25.md`, PR n° 138) prépare de quoi le compiler.
