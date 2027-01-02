# Le plan de la suite bureautique

**Accepté par le propriétaire le 2 janvier 2027 (Q-199).** Grassfield Writer, Grassfield Tables et Grassfield Presenter, à partir de WordCraft, GridCraft et DeckCraft, avec la disposition et
les raccourcis de Word, Excel et PowerPoint. Le but : qu'une personne qui vient de Windows ou de macOS ne soit pas dépaysée. **Grassfield PDF**, à partir de PdfCraft, les rejoint le même jour,
juste après Writer (Q-200, § 4). Le comment est dans l'ADR-0132.

## 1. Deux règles

- **Le travail commence maintenant, dans les dépôts de la suite. Rien n'entre dans Grassfield avant la 1.0** (Q-163), et les preuves de la 1.0 gardent la priorité.
- **On débranche plus qu'on ne supprime.** Les projets d'origine sont passés de la 0.9 à la 0.22 en dix semaines. Une suppression au milieu de leur code rendrait leurs corrections plus difficiles à
  reprendre ; on supprime seulement ce qui ne touche à rien d'autre.

## 2. Le superflu

| Décision | Quoi |
|---|---|
| **Retiré** | Le bouton Discord et les liens ArtCraft ; leurs logos et leur nom, dont la licence n'est pas libre ; leur lanceur et leur canal « Nightly » ; la mise à jour intégrée, puisque Mise à jour de logiciels s'en charge ; les versions web, Windows, macOS et FreeBSD |
| **Éteint ou caché** | L'accès des agents, éteint d'origine, utile plus tard pour José ; le code Python dans les classeurs ; « Dicter », qui ne fait rien ; les onglets Développeur et Citations, que la personne peut remettre |
| **Remplacé** | Le téléchargement des langues depuis GitHub, par les dictionnaires du système ; « Partager », qui n'ouvre qu'Enregistrer sous, par le partage de Grassfield (chantier 3, caché d'ici là) |
| **Gardé** | Le reste, même peu utilisé |

## 3. Les chantiers

| # | Chantier | Fini quand | État |
|---|---|---|---|
| 1 | **L'essai de fidélité** de Writer, sur une trentaine de vrais fichiers faits avec Word, comparés avec LibreOffice | **aucun contenu perdu après l'enregistrement, et au moins 27 documents sur 30 affichés aussi bien qu'avec LibreOffice** (seuil fixé par le propriétaire avant l'essai) ; sinon la suite s'arrête | attend les fichiers ; un premier passage sur sept documents fabriqués n'a rien perdu |
| 2 | **Une base propre** : l'ADR, le superflu débranché, la même version de `craft-libs` pour les trois apps, un paquet Arch | Writer se construit depuis nos dépôts et ne contacte aucun serveur tout seul | Writer : branche poussée le 2 janvier, à relire. La recette du paquet marche ; reste à l'installer sur un vrai système, puis la même version de `craft-libs` et le même travail pour Tables et Presenter |
| 3 | **L'intégration**, faite une fois dans `craft-libs` : la barre de menus, les couleurs, la police, les symboles, le style de raccourcis, les boutons de fenêtre, le partage | Writer a sa place dans Grassfield, avec la disposition de Word | attend le chantier 1 |
| 4 | **La solidité** de Writer : plusieurs fenêtres, la récupération après un arrêt, le lecteur d'écran, la revue de sécurité | aucun cas connu de perte de travail | à faire |
| 5 | **Grassfield PDF** (§ 4) | son essai sur 30 vrais PDF passe, et sa revue de sécurité aussi | à faire, après Writer |
| 6 | **Tables**, puis **Presenter** | chacun passe le même essai, avec ses propres fichiers | à faire |

Les chantiers 1 et 2 avancent ensemble.

**Writer, le 2 janvier 2027** (`grassfieldhq/writer`, branche `claude/dreamy-thompson-tepxu6`). L'app s'ouvre en français sous notre nom, et n'a tenté aucune connexion en 20 secondes ; WordCraft en tente une dès l'ouverture.
L'orthographe française lit le dictionnaire du système. Les tests de WordCraft passent sans notre interrupteur, sauf un sur la taille d'une vignette, qui échoue pareil sur leur code intact. Deux choses apprises :

- **Le paquet demande trois polices libres**, Carlito, Caladea et Liberation, aux mêmes largeurs que Calibri, Cambria et Arial. Sans elles, un document Word se coupe ailleurs.
- **`craft-libs` n'a pas eu besoin de changer** : Writer garde la version que WordCraft épingle.
- **L'app est grosse** : 231 Mo une fois installée, contre 277 Mo pour WordCraft. C'est presque tout du code, pas des images ni des polices ; la réduire est pour le chantier 4.

**Pourquoi l'essai décide.** Le 2 janvier 2027, les trois projets se disent en alpha, prêts pour un vrai travail à 63 % (WordCraft), 50 % (GridCraft) et 55 % (DeckCraft), et aucun ne dit avoir été
essayé sur un ensemble de vrais fichiers.

D'ici là, LibreOffice reste l'app des documents, et ce qui les montre dans Regard (Q-69).

## 4. Grassfield PDF

**Pourquoi avant Tables et Presenter.** La Visionneuse lit, cherche et imprime un PDF ; rien dans Grassfield ne permet de l'annoter, de remplir un formulaire ou de signer (`docs/specs/preview.md`).
Pour les tableaux et les présentations, LibreOffice est là. Et PdfCraft est de la même famille : la même bibliothèque, la même licence, le même superflu à débrancher.

- **Chacun son rôle.** La Visionneuse reste l'app qui ouvre les PDF. Son bouton « Modifier » ouvre Grassfield PDF, quand il est installé.
- **Pas de copie d'Acrobat.** L'exception de Q-199 ne vaut pas ici : R-0.4 s'applique, l'habitude sans la forme.
- **L'essai** : 30 vrais PDF, dont des formulaires, des documents signés et des scans. Aucun contenu perdu après l'enregistrement, et au moins 27 affichés aussi bien que dans la Visionneuse.
- **Une revue de sécurité à lui.** Un PDF vient souvent d'un inconnu, et peut porter du code : les scripts d'un document restent éteints jusqu'à cette revue. Un passage masqué doit être retiré du fichier,
  pas recouvert, et une signature doit être reconnue par un autre programme.
- **Ce qu'on ne promet pas encore**, d'après ses auteurs (version 0.24.0, en alpha) : modifier le texte d'un PDF est fragile sur de vrais fichiers, et la lecture des scans ne connaît pas les accents. Ils
  l'estiment prêt à 66 % pour l'essentiel, à 50 % pour tout ce que fait Acrobat Pro. Nous ne l'avons pas encore essayé.

## 5. Ce qui attend le propriétaire

- Renommer les dépôts `writer`, `Tables` et `Presenter` en `grassfield-writer`, `grassfield-tables` et `grassfield-presenter`.
- Une trentaine de `.docx` faits avec Word, sans données privées.
- Plus tard, pour Grassfield PDF : un fork de `storytold/pdfcraft`, nommé `grassfield-pdf`, et une trentaine de vrais PDF, sans données privées.
- Approuver l'icône de chaque app quand elle sera dessinée.
