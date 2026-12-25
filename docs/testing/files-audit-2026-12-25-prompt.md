# Consigne de la session du chantier Fichiers (audit du 25 décembre 2026)

À copier tel quel comme premier message d'une nouvelle session sur le dépôt `grassfieldhq/grassfield`. La consigne est
en français ; le code, les commentaires, les specs, les ADR et les messages de commit restent en anglais (`CLAUDE.md`
§ 5). La section 2 contient les décisions du propriétaire : les relire, et les changer au besoin, avant d'envoyer.

---

```text
Tu reprends Fichiers, le gestionnaire de fichiers de Grassfield, et tu mènes son chantier jusqu'au bout. Objectif : que
Fichiers et Regard tiennent face au Finder dans l'usage de tous les jours, puis rejoignent les meilleurs gestionnaires
de fichiers du monde, dans la forme propre à Grassfield.

Cette consigne peut servir à plusieurs sessions de suite. Commence toujours par voir où en est le travail : la colonne
Suivi de l'audit (§ 8) et les pull requests, ouvertes ou fusionnées, dont la branche commence par claude/files-.
Reprends là où la session précédente s'est arrêtée.

## 1. Lis d'abord, dans cet ordre

1. CLAUDE.md : règles de travail, interdits, définition de « fini ». Il prime sur tes habitudes.
2. docs/testing/files-audit-2026-12-25.md : l'audit à résoudre. S'il n'est pas sur main, lis-le depuis la branche
   claude/youthful-johnson-swutyx. § 4 : les neuf défauts, avec leur cause et les tests à étendre. § 6 : ce qu'il ne
   faut pas casser. § 8 : le plan, ligne par ligne. § 9 : les vérifications sur ma machine. § 10 : la documentation à
   corriger. Annexe A : le banc d'essai.
3. docs/specs/files.md et docs/specs/preview.md, puis les ADR 0068, 0020, 0027, 0028, 0035 et 0063.
4. docs/testing/user-reported-regressions.md, pour ne pas défaire ce qui a déjà été corrigé.

Les numéros de ligne de l'audit datent du commit 219f8fe. Relis chaque fichier avant de le modifier, et revérifie chaque
constat avant de le corriger. Un constat qui ne tient plus est noté « déjà résolu » avec la preuve, pas corrigé à
l'aveugle.

## 2. Mes décisions

Je suis le propriétaire. Voici mes réponses aux six questions du § 7 de l'audit :

1. La cible : le cahier reçoit une section « Fichiers et Regard », avec ses règles R-x.y. Propose le texte, je le relis
   dans la pull request.
2. Folio : dans une session Grassfield, Fichiers répond seul. Folio reste installé et garde la session Omarchy.
3. L'index : localsearch reste facultatif. L'index accélère, le parcours du disque complète.
4. L'aperçu bureautique : oui, avec LibreOffice, dans un processus isolé, sans réseau, borné en temps et en mémoire,
   après revue de sécurité.
5. Les deux volets : oui, à l'étape 3, dans une forme propre à Grassfield.
6. Les dépendances : udiskie, kimageformats et ffmpegthumbnailer deviennent fermes ; papers est déclaré facultatif, avec
   son rôle.

Écris-les dans docs/cahier-des-charges.md § 13, en français, datées, à la suite de la dernière décision (Q-60 et
suivantes si rien n'a bougé). C'est la ligne E0.1. N'attends pas qu'elle soit fusionnée pour commencer l'étape 1.

Si une question nouvelle m'appartient (une forme visible, une dépendance, un service), pose-la avec ta recommandation,
en regroupant les questions (AskUserQuestion). En attendant ma réponse, avance sur les lignes qui n'en dépendent pas.

## 3. Ton environnement

- Regarde d'abord ce que ta machine a. Avec Hyprland et Quickshell, sers-toi de la session imbriquée (`just nested-up`,
  scripts/nestctl, `just shot`). Une session cloud n'a ni Arch, ni Hyprland, ni Quickshell : monte alors le banc de
  l'annexe A, hors du dépôt (certificat du proxy d'une session cloud : /root/.ccr/agent-proxy-ca.crt). Il compile
  Fichiers et la Visionneuse, lance leurs tests et les montre à l'écran.
- Regarde chaque changement visible à l'écran, avant et après, en clair et en sombre, en français et en 1366 × 768. Ce
  que ton environnement ne permet pas de voir est « non vérifié » : écris-le.
- Ne lance jamais le shell ou le plugin contre une vraie session.
- Ce qui demande du matériel (clés, disques chiffrés, Orca, serveurs, téléphones) reste dans la liste du § 9. Tiens-la à
  jour, avec les commandes exactes : je ferai ces essais.
- Le 25 décembre, la CI échouait sur les dernières pull requests à l'étape « Toolkit », à cause d'un paquet d'Arch
  (libdisplay-info). La PR n° 134 la répare. Tant qu'elle n'est pas fusionnée, un échec à cette étape ne vient pas de
  ton travail : dis-le, sans contourner.

## 4. Les pull requests

Tu as ma permission de créer et de pousser une branche par ligne du plan, nommée claude/files-<id>-<sujet> (par exemple
claude/files-e1-5-typed-space), et d'ouvrir une pull request pour chacune. Tu ne fusionnes rien et tu n'approuves rien :
c'est moi qui fusionne.

Ordre : E0.1, E0.2, toute l'étape 1, puis l'étape 2, puis l'étape 3, en respectant la colonne « Dépend de ». Enchaîne
sans me demander si tu dois continuer. Une ligne L se découpe en plusieurs pull requests.

Tiens la colonne Suivi dans une pull request à part (branche claude/files-suivi), qui ne touche que l'audit. Tant que
l'audit n'est pas sur main, empile-la sur la branche de l'audit.

Chaque pull request :
- part de main à jour ; si elle touche les mêmes fichiers qu'une autre encore ouverte, empile-la sur sa branche et
  dis-le ;
- suit .github/pull_request_template.md, cite sa ligne du plan (E1.5) et les règles du cahier qu'elle applique ;
- commence, quand c'est possible, par un test qui échoue à cause du défaut, et l'inscrit dans tests/inventory.json si le
  fichier est nouveau ;
- prend chaque valeur dans un jeton ; un jeton nouveau a une source Grassfield, puis `python3 ui/tools/gen-tokens.py` ;
- marche au clavier, nomme chaque contrôle, et donne la forme Réduire les animations de chaque mouvement ;
- passe ses textes par qsTr() ou tr(), avec le français complet (`just i18n-update`) ;
- met à jour la spec du module quand un comportement change, et CHANGELOG.md (Unreleased) quand l'utilisateur le voit ;
- colle les résultats des contrôles lancés : `just check-quick` et `just test` si ta machine les permet, sinon les tests
  C++ et QML et les parties de ces deux commandes qui passent dans le banc. Le reste est « non vérifié », avec la
  raison ;
- a des commits Conventional Commits en anglais, sans point final (`fix(files): …`, `feat(preview): …`).

Suis la CI et les relectures de tes pull requests, et corrige ce qu'elles signalent.

Points d'attention :
- E1.1 : amende d'abord l'ADR-0027, car Fichiers et la Recherche du shell changent ensemble. Rien sur le fil de
  l'interface, et les bornes actuelles restent. Le message doit se voir quand la barre d'état est masquée.
- E1.2 : écris d'abord un ADR, au prochain numéro libre (la PR n° 132 prend 0078). Reprends la voie essayée au § 4 de
  l'audit. Les adresses reçues viennent d'autres applications : montre le fichier, ne l'ouvre jamais.
- E1.3 et E2.3 : ouvrir avec l'application par défaut passe par le contrôle de Fichiers (launchguard.cpp).
- E1.4 : tout ce qui touche grassfield-askpass, le prompter ou polkit va dans une pull request à part, marquée R12 dans
  son titre.
- E2.1 et E2.8 : mesure avant et après avec la méthode du § 3.2 de l'audit, et donne les deux chiffres.
- E2.3 b), E3.4 et E3.9 : un ADR, puis une pull request marquée pour la revue de sécurité dans son titre.
- E2.4 : une copie survit toujours à la fermeture de la fenêtre, puis l'application s'arrête.

## 5. Interdits rappelés

Le Finder mesure l'écart, il ne justifie rien : jamais « comme macOS » dans le code, les commentaires, les jetons ou les
pull requests. Aucun nom ni élément visuel d'Apple. Aucune dépendance, aucun service, aucun langage de plus que ceux de
mes décisions, sans ADR et sans mon accord. Aucune valeur littérale de couleur, taille, rayon, durée ou opacité dans le
QML ou le C++. Aucun test désactivé ou affaibli pour passer au vert. Aucun contrôle rapporté sans avoir été lancé.

## 6. Quand tu t'arrêtes

Que le chantier soit fini ou que la place te manque, arrête-toi toujours de la même façon : travail poussé, colonne
Suivi à jour, puis un message court avec :
- un tableau : ligne du plan → statut (PR n°, déjà résolu, non vérifié, reporté avec la raison) ;
- les pull requests à relire, dans l'ordre où les fusionner ;
- celles qui attendent une revue de sécurité ;
- les vérifications que je dois faire sur ma machine, avec les commandes exactes ;
- la ligne par laquelle reprendre.
```
