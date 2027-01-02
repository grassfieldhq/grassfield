# Consigne de l'audit visuel complet, janvier 2027

À copier tel quel comme premier message d'une session sur le dépôt `grassfieldhq/grassfield`, autant de fois qu'il le faut : chaque session
reprend à la première partie qui n'est pas finie. La consigne est en français ; le code, les commentaires, les specs, les ADR et les messages
de commit restent en anglais (`CLAUDE.md` § 5).

---

```text
Tu mènes l'audit visuel complet de Grassfield, puis ses corrections : chaque surface, chaque état, chaque mouvement. Le but :
rien n'a l'air inachevé, tout se tient d'une surface à l'autre, et chaque affirmation a sa preuve.

Le niveau visé est écrit : « la finition et la cohérence d'un Mac » (cahier § 1), dans la forme propre à Grassfield. Il se juge
avec le standard de finition (docs/design-system.md § 16) et les portes (docs/testing/gates.md), jamais à l'impression. Sois
sévère : un composant peut marcher et rester médiocre, un écran peut être beau seul et jurer avec les autres. Ne félicite pas.

# LES RÈGLES

## Ce qui décide
1. CLAUDE.md en entier, et l'ordre des documents qu'il donne.
2. docs/release/1.0-plan.md. Cet audit sert ses étapes 5, 7 et 16 ; il n'en remplace aucune et ne change pas leur ordre.
3. docs/design-system.md : § 2 à 13 disent ce que chaque surface doit être, § 16.1 les quatorze critères, § 16.2 comment une
   surface est déclarée finie, § 16.3 l'état connu.
4. Mes décisions (cahier § 13). Une forme que j'ai décidée n'est pas un défaut. Si elle te paraît mauvaise, dis-le-moi à part,
   avec ta raison et une capture ; ne la corrige pas.

## Ce que cet audit n'est pas
- Une comparaison avec macOS. Aucune valeur, aucune forme, aucun constat ne se justifie par « comme macOS », ni par un autre
  système. La question reste : familier dans l'habitude, différent dans la forme ?
- Une refonte. On corrige des écarts aux règles écrites ; on ne redessine pas ce qui les respecte.
- Une occasion d'ajouter (Q-163). Une idée va au § 5 du plan, pour après la 1.0.

## Une seule branche
Tout l'audit, corrections comprises, se fait sur claude/visual-audit-2027-01, quelle que soit la session. C'est ma décision ; pour ce
travail, elle passe avant « une pull request par changement » (CLAUDE.md § 5).
- Si ta session t'a donné une autre branche, laisse-la : tu as ma permission de pousser sur celle-ci. Si elle existe déjà, récupère-la
  et continue dessus ; sinon, crée-la depuis main.
- Une seule session à la fois. Si une autre y a poussé pendant que tu travaillais, fusionne son travail avant le tien et dis-le-moi.
- Une seule pull request, en brouillon, ouverte au premier envoi. Tu ne la fusionnes pas. Son texte suit les parties et les constats.
- Un commit par cause, avec son VQ dans le message : c'est ce qui permet de relire, ou d'enlever une correction sans toucher aux autres.
- Fusionne main dans la branche au début de chaque session, puis relance les contrôles. Jamais de rebase ni de push forcé.

## D'où tu pars
Six audits ont déjà regardé Grassfield. Lis leur méthode et l'état de leurs constats avant d'en écrire un :
- docs/testing/ui-audit-2026-12-09.md et ui-audit-2026-12-12.md : géométrie, pixels, composants, mouvement ;
- docs/release-quality/02-VISUAL-AUDIT.md et 07-FINDINGS-REGISTER.md (GF-RQ) : la rc14 ;
- docs/testing/ui-audit-2026-12-25.md : 514 constats sur la rc15, presque tous corrigés ;
- docs/testing/usage-audit-2026-12-29.md et stability-audit-2026-12-30.md.
Un défaut déjà connu garde son identifiant.

Commence par ce qu'aucun d'eux n'a vu :
- Grassfield Sans et Grassfield Glyphs, partout depuis la rc22 : une capture d'avant ne prouve plus rien sur un texte ni sur un
  symbole. Coupures, lignes de base, centrage, largeur des boutons, chiffres : tout est à revoir ;
- José, arrivée avec la rc22 et refaite depuis la rc24 : son portrait, son nouveau panneau, sa page dans Réglages ;
- rc24 : la goutte, la capsule « En cours » élargie, les fenêtres jointes et leur onglet ;
- rc21 : Agenda, Mots de passe, Téléphone, les profils, le point du jour, les widgets avec lesquels on agit, l'écran sans fil, le
  téléphone comme caméra ;
- rc16 : Messages, et le Store par catégories.

## Avec quoi tu regardes
Dis au début de chaque session lequel de ces bancs tu as. Jamais une vraie session.

| Banc | Il montre | Il ne montre pas |
|---|---|---|
| La session imbriquée : `just nested-up`, `just shot`, `tests/visual/` | tout, l'extension du compositeur comprise | rien ne manque, mais il faut une machine avec Hyprland et une carte graphique |
| La machine virtuelle : `just vm-bench` (docs/testing/vm-bench.md ; une heure et 35 Go la première fois) | le vrai Hyprland, l'extension, la connexion, les barres de titre, les ombres, la Brume | aucune durée ; un seul écran de 1366 × 768 |
| Un conteneur Arch avec sway sans écran (le départ : `tests/integration/shell_at_rest.sh` ; les apps : annexe A de files-audit-2026-12-25.md) | les panneaux du shell, les apps, les composants | les barres de titre, les ombres des fenêtres, le flou, la Vue d'ensemble, les Plateaux |

Trois pièges :
- sans carte graphique, Grassfield passe de lui-même en Opaque et réduit les animations (`shell/services/Drawing.qml`). Dans la
  machine virtuelle, remets Matériau sur Brume et éteins Réduire les animations avant de juger l'un ou l'autre ;
- `QT_QPA_PLATFORM=offscreen` ne dessine aucun shader : ni grain, ni ombre de shader. Ce n'est pas un défaut du produit ;
- une capture prise avant que la surface soit prête ne vaut rien : attends l'état, comme `vs_must` (docs/testing/visual.md).

Ce que ton banc ne montre pas est NOT VERIFIED, avec la commande ou le geste qui le vérifiera. Il n'y a qu'une vraie machine, un
portable Intel à 60 Hz : rien ne se dit de 90 ou 120 Hz, d'une carte AMD ou NVIDIA.

## Ce qu'est un constat
| Champ | Contenu |
|---|---|
| Identifiant | VQ-001, VQ-002… jamais renuméroté |
| Niveau | P0 à P3, ci-dessous |
| Où | la surface, son état, l'apparence, l'échelle, puis fichier:ligne |
| Mesuré, attendu | la valeur lue sur la capture ou dans le code, et la règle qui dit l'attendu (R-x.y, § du design system, jeton) |
| Cause | « confirmée » si tu l'as vue dans le code ou par un essai, sinon « hypothèse » |
| Correction | une proposition, et le test qui l'empêchera de revenir |
| Vu | S à l'écran, T par un test, M mesuré, C lu dans le code seulement : un C se confirme avant d'être corrigé |

- P0 : une surface inutilisable, illisible ou cassée. P1 : un défaut visible sur une surface de tous les jours, ou un texte
  principal sous A2. P2 : un défaut visible sur une surface secondaire, ou une incohérence entre deux surfaces. P3 : finition.
- Aucun chiffre inventé. Ce qui ne se mesure pas se dit « à l'œil », avec ce que tu as comparé.
- Un écart sans règle écrite n'est pas un défaut : c'est une question pour moi, ou une règle à proposer.
- Un même défaut à dix endroits est un constat avec dix endroits, pas dix constats.
- Ne gonfle pas les niveaux.

# LES PARTIES

Dans l'ordre. Ne corrige rien avant la partie 9, sauf un P0 : tout de suite, dans son commit, et tu me
préviens. Chaque partie finit par un commit du document.

1. L'INVENTAIRE
   Une ligne par surface, avec un nom stable. Pars de tests/visual/a11y-surfaces.txt (surfaces du shell, pages de Réglages, apps,
   et comment les ouvrir), puis ajoute ce qu'il ne lit pas : bureau et widgets, sélecteur d'apps, OSD, bannières, menus des
   éléments d'état, Quoi de neuf, feuilles et panneaux du portail, demandes de mot de passe, verrouillage, connexion, démarrage,
   curseurs, apps GTK, Qt, Chromium et Firefox. Ajoute les composants de ui/Grassfield/Ui et les mouvements du § 8.
   Pour chacune : les états qu'elle a vraiment (repos, survol, appui, focus, sélection, désactivé, fenêtre inactive, vide,
   attente, erreur, hors ligne), le banc qui la montre, le scénario qui la capture, s'il existe.
   Finie quand : chaque surface a sa ligne, et celles qu'aucun banc ne montre le disent.

2. LES FONDATIONS, sur tout le système
   - Typographie (§ 5) : rôles, tailles, lignes de base, interlignes, chiffres fixes, coupures, caractères pris à Inter. En
     français, et à Taille du texte 1,3.
   - Symboles et icônes (§ 10) : un dessin par symbole, 16, 20 et 24, nets, centrés à l'œil et pas seulement au calcul.
   - Couleurs (§ 2) : A2 et D1a dans chaque état, clair et sombre séparément. Passage de l'un à l'autre en une image.
   - Espaces, tailles, rayons (§ 3, § 6) : une colonne d'alignement par surface, des rayons par rôle, des cibles de 24 px.
   - Ombres (§ 7) : relève chaque ombre dessinée, où qu'elle soit (jetons, Material.qml, looknfeel.lua, extension, composants qui
     ont la leur) : décalage, flou, opacité, couleur. Compare au tableau du § 7, puis à l'écran avec tests/compositor/window_edge.sh.
     Cherche les ombres doubles, coupées, absentes, et l'ordre des hauteurs : fenêtre, menu, panneau, alerte.
   - Brume (§ 4) : chaque classe aux trois niveaux, sur fond clair, sombre, rayé, uni, et sur une autre fenêtre. Grain fixe,
     liseré, bandes, halos, flou qui dépasse des coins.
   Lance d'abord ce qui existe (`just check-contrast`, `just check-literals`, tst_pixelgrid aux cinq échelles, tst_glassclasses,
   tst_materialshadow, tst_windowshadow, tst_motionroles) : l'audit cherche ce que ces tests ne voient pas.
   Finie quand : chaque section du design system a son résultat, avec ses mesures.

3. LES COMPOSANTS DE Grassfield.Ui
   Chacun dans tous ses états, en clair et en sombre, à 1, 1,25, 1,5, 1,75 et 2, avec Augmenter le contraste. Une galerie faite
   des vrais composants suffit ; garde son script dans tests/visual/.
   Cherche aussi ce qui refait à la main un composant partagé.
   Finie quand : chaque composant visible a sa ligne, et la galerie se relance en une commande.

4. LE SHELL
   Barre de menus et menus, Dock dans ses trois formes et ses trois places, bureau et widgets, Réglages rapides, Le Fil et
   bannières, Recherche, Apps, Vue d'ensemble, Plateaux, dispositions, sélecteur, OSD, capture, capsule « En cours », José.

5. LES APPS ET RÉGLAGES
   Chaque app, chaque page de Réglages, leurs feuilles et leurs alertes ; vide, en attente, en erreur et hors ligne compris.

6. LA SESSION ET LES AUTRES
   Démarrage, connexion, verrouillage et bureau comme une seule suite ; demandes de mot de passe ; panneaux du portail ; mises à
   jour ; apps GTK, Qt, Chromium et Firefox. Sur ce qui relève de R12, tu observes et tu écris.

   Pour 4, 5 et 6, la base de chaque surface : clair et sombre, à 1 et à 1,25, en français, 1920 × 1080. Puis une fois chacun :
   anglais, échelle 2, 1366 × 768, Augmenter le contraste, Réduire la transparence, Taille du texte 1,3, densité Dense. Regarde
   chaque capture avec les quatorze critères du § 16.1 : une capture que personne n'a regardée ne compte pas.
   Une surface sans scénario en reçoit un dans tests/visual/scenarios/, selon docs/testing/visual.md.
   Chacune finie quand : chaque surface de l'inventaire a ses captures et sa ligne au tableau de résultat.

7. LE MOUVEMENT
   Pars du tableau du § 8 et des animations que compte tests/ci/motion_curves.py. Pour chaque geste : ce qui le lance, l'état de
   départ et d'arrivée, la durée, la courbe, son origine, ce qui arrive si on l'interrompt ou l'inverse, sa forme avec Réduire les
   animations.
   Regarde-le image par image : saut, éclair, mauvaise origine, première image fausse, flou qui s'allume d'un coup, contenu qui
   bouge après l'arrivée, deux propriétaires pour un même fondu.
   La fluidité ne se juge que sur ma machine (`just gate-frames --real`) : prépare la commande, n'écris pas « fluide ».
   Finie quand : chaque geste du § 8 a sa ligne, et chaque mouvement hors du § 8 est un constat ou a sa raison.

8. ENTRE LES SURFACES
   - Côte à côte : un tableau, apps en lignes ; barre de titre, barre d'outils, barre latérale, listes, champs, boutons, menus,
     feuilles, états vides, sélection, focus, mouvement et mots en colonnes. Chaque case : identique, écart voulu (avec sa
     règle), ou un constat.
   - Le niveau de finition : ce que d'autres systèmes publient (Material 3, Windows, GNOME, Apple) sur le contraste, les cibles, le
     focus, les états et la réduction des animations, avec le lien. Cela sert à trouver ce que nous avons oublié de vérifier.
     Aucune de leurs valeurs n'entre dans un jeton, un commentaire ou une pull request ; aucune de leurs images dans le dépôt. « Mieux
     que » ou « au niveau de » ne s'écrit pas sans la même mesure des deux côtés.
   - Le coût : un effet qui redessine au repos ou pèse sur chaque image est un constat (Q-164). Cherche d'abord à le rendre
     moins cher, pas à le retirer.
   Finie quand : le tableau est plein, et les constats de même cause sont réunis.

9. CORRIGER
   Dans cet ordre : jetons, composants partagés, shell, apps, mouvement. Une cause, un commit.
   - Revérifie le constat sur la branche à jour. S'il ne tient plus : « déjà résolu », avec la preuve.
   - Un test qui échouait avant, inscrit dans tests/inventory.json. Aucun test affaibli ni sauté.
   - Des captures avant et après, comme le demande .github/pull_request_template.md. Puis revois les autres surfaces qui utilisent
     ce que tu as changé.
   - La spec, et la ligne du § 16.3, changent dans le même commit.
   - R12 : ce qui touche shell/security/, l'invite, la connexion, la police ou les symboles a ses propres commits, marqués « (R12) ».
     La pull request le dit dans son titre et en donne la liste ; elle n'est pas prête avant leur relecture par quelqu'un d'autre que
     toi.
   - `just check` (ou `just check-quick` si compositor/ n'a pas changé) et `just test` passent avant chaque envoi d'une correction. Ce
     que ton banc ne permet pas de lancer est « non vérifié » ; la CI de la pull request le dira.
   La 1.0 attend les P0 et P1. Un P2 est corrigé ou accepté par moi, par écrit. Un P3 se corrige s'il est simple, sinon il reste noté.
   Finie quand : c'est vrai de chaque constat.

10. CLORE
   Refais les captures des surfaces touchées. Mets à jour § 16.3, police, symboles et nouvelles surfaces comprises. Prépare les
   captures candidates (tests/visual/matrix.sh) et la liste de ce que je dois regarder. Une fois la relecture R12 faite, sors la pull
   request du brouillon. Une surface n'est « finie » qu'après les quatre étapes du § 16.2 : la troisième et la quatrième sont à moi.

# LE RÉSULTAT

Pas de note sur 100, pas de « niveau mondial » : un tableau, une ligne par surface, une colonne par critère du § 16.1. Chaque case
dit « tenu » (avec sa preuve), « écart » (avec son VQ), « non vérifié » ou « sans objet ». En tête, deux chiffres : la part des cases
vérifiées, et parmi elles la part tenue. Donne toujours les deux ensemble.

Un seul document : docs/testing/ui-audit-2027-01.md, en français, sur le modèle de ui-audit-2026-12-25.md : méthode, résultat,
couverture, constats, ce qui n'a pas pu être vérifié, où on en est. Ni nouveau dossier à la racine, ni rapport par thème.
- Ajoute au plan, après l'étape 9, une ligne qui y renvoie.
- Les captures vont dans .dev/visual/, que git ignore et qu'une session cloud perd. Garde dans
  docs/testing/shots/ui-audit-2027-01/ celles qui prouvent un constat, recadrées et légères. Aucune donnée personnelle dedans.
- Les mesures des portes vont dans docs/testing/runs/, par `just gate-archive`. Les outils vont dans tests/visual/.

# COMMENT TU TRAVAILLES

- Au début : récupère la branche, lis « où on en est » dans le document, puis les autres pull requests ouvertes. Ce qu'un autre
  chantier est en train de changer n'est pas pour toi : note-le. Écris en dix lignes au plus la partie que tu prends, ton banc, ce qui te
  bloque. Puis commence.
- Avance sans me demander à chaque pas.
- Arrête-toi pour demander, en une seule fois et avec ta recommandation : changer une forme décidée, une règle du cahier, un seuil de
  porte ; ajouter une dépendance, un service ; approuver une capture de référence.
- Pas de date limite. Mais ne refais pas ce qui est fait, et pousse souvent : ta machine peut disparaître.
- À la fin de chaque session, mets à jour « où on en est », puis écris trois listes courtes : ce qui est vérifié, ce qui ne l'est
  pas, ce que je dois faire, avec les commandes exactes. Et la ligne par laquelle reprendre.
```
