# Le plan de l'image

**Décidé par le propriétaire le 2 janvier 2027 (Q-201).** La 1.0 est une image à installer, **Grassfield OS**, construite sur Omarchy. L'indépendance vis-à-vis d'Omarchy n'en fait pas partie. C'est le **lot 15** du cahier (§ 12), une exception
à Q-163. Le pourquoi et le comment sont dans l'[ADR-0133](../decisions/ADR-0133-the-1-0-is-an-image-on-omarchy.md).

## 1. Ce que la personne reçoit

- Elle télécharge un fichier, le met sur une clé USB et installe. Elle n'ouvre jamais un terminal et n'a pas besoin de connaître Omarchy.
- Tout porte le nom de Grassfield, de l'installateur à l'écran de connexion. Omarchy est cité dans À propos et dans les licences.
- Il n'y a qu'une session. Celle d'Omarchy n'est proposée nulle part ; elle reste un secours si Grassfield échoue plusieurs fois de suite (*à confirmer*).
- Les mises à jour passent par Mise à jour de logiciels, comme aujourd'hui.

**Grassfield sur un Omarchy existant** reste possible pour les testeurs, avec le même script, sans la promesse de la 1.0 (*à confirmer*).

## 2. Ce qui n'y est pas

L'indépendance vis-à-vis d'Omarchy (Q-162 : une étude après la 1.0), les processeurs ARM, un système préinstallé par un fabricant, la suite bureautique, la calculatrice et l'éditeur de Grassfield (§ 3).

## 3. Les apps de l'image (Q-202)

Comparé à la liste d'Omarchy 4.6.3 (`install/omarchy-base.packages`). Le principe vient du propriétaire ; les lignes marquées ◦ sont proposées et *à confirmer*.

| Ce qui vient d'Omarchy | Dans la 1.0 | Pourquoi, et ce qu'il faut avant |
|---|---|---|
| Folio, foot, Omasnap, Omaview | retirés | doublons de Fichiers, Terminal, Capture et la Visionneuse, qui doit ouvrir par défaut les images, les sons et les vidéos |
| Aether, Cliamp, Obsidian, Omawrite, Pinta, Hype, Monologue, Fantasi, Flowtunes, les apps web | retirés | pour quelques personnes seulement ; le Store propose ceux des dépôts d'Arch |
| Google Chrome ◦ | retiré | Sanaga est le navigateur (ADR-0055). Chrome n'est pas libre, et son droit de redistribution n'est pas vérifié. Chromium reste dans le Store |
| HEY, qui ouvre les adresses e-mail ◦ | remplacé par Thunderbird | sans lui, un clic sur une adresse n'ouvre rien |
| Superwhisper ◦ | retiré, Voxtype à la place | il n'est pas libre, et Réglages › Clavier règle déjà Voxtype |
| LibreOffice | **gardé** | la suite de Grassfield est en alpha ; il part quand elle remplit les trois conditions ci-dessous |
| Omacalc, Plain | **gardés** | la calculatrice et l'éditeur de Grassfield viennent après la 1.0, par une mise à jour |
| Omacut, Signed, LocalSend, Papers | gardés | rien ne les remplace |
| Docker, Podman, PostgreSQL, Ruby, .NET, Neovim, tmux et les autres outils de développement ◦ | à trier à l'étape 2 | retirés, sauf ceux que Grassfield ou Omarchy appellent ; `grassland` les installe en une commande |

**Après la 1.0**, LibreOffice part quand la suite :
1. ouvre ce que les gens reçoivent. Au 2 janvier 2027, d'après ses propres documents : `.xls` sans sa mise en forme, `.ods` en valeurs seules, `.odp` et `.pptm` pas du tout ;
2. fait les pages de Regard à sa place, dans le même bac à sable (ADR-0085). Les trois apps savent écrire un PDF en ligne de commande ; il reste à les y brancher, à comparer les pages à celles de LibreOffice, puis la revue de sécurité ;
3. parle français partout (Writer le fait ; Tables et Presenter, en partie), et n'est plus en alpha (les trois le sont).

*Proposé* pour les deux apps à faire, chacune avec son ADR avant le code : la calculatrice, une app Qt Quick avec `Grassfield.Ui` sur un moteur en Rust déjà écrit (`fend-core`, MIT, ou `numbat`, MIT ou Apache-2.0), que la Recherche
partage ; l'éditeur, une reprise de Plain (MIT, Qt Quick et C++) avec `Grassfield.Ui`, et Zed dans le Store pour qui programme.

## 4. Les étapes

« Qui » : **A** un agent, **P** le propriétaire. Une pull request par sujet. R12 : relecture de sécurité par un autre lecteur que l'auteur.

| # | Étape | Qui | Finie quand | État |
|---|---|---|---|---|
| 1 | **La base, telle quelle.** Construire l'image d'Omarchy sans rien changer et l'installer dans une machine virtuelle, puis y mettre Grassfield avec notre script. | A | on connaît la taille, la durée de construction, ce qui marche et ce qui manque ; une estimation du reste s'appuie dessus | à faire |
| 2 | **La liste des paquets** (§ 3), tenue dans le dépôt. | A, puis P | un test échoue si un programme que Grassfield appelle n'est fourni par aucun paquet de la liste, ou si Omarchy change la sienne ; le propriétaire a confirmé les lignes ◦ | à faire |
| 3 | **Le dépôt de l'image**, `grassfieldhq/grassfield-iso`, et le paquet `grassfield-os` (ADR-0133, D-3 et D-4). | P crée le dépôt, A | une image à notre nom s'installe en machine virtuelle et ouvre Grassfield sans une commande | à faire |
| 4 | **Sans session Omarchy** : connexion, Réglages, et les migrations qui remettent une app retirée. R12. | A | une mise à jour d'Omarchy simulée ne ramène rien ; le secours s'ouvre quand Grassfield échoue, et dit comment revenir | à faire |
| 5 | **Le Store connaît l'image.** Trois défauts déjà trouvés : sa liste des apps supprimables date d'avant Omarchy 4.6.3 ; il refuse de supprimer LibreOffice, contre l'ADR-0046 (D2) ; il ne reconnaît pas HEY ni Zoom comme des apps web. R12 pour les deux premiers. | A | chaque app de l'image se supprime depuis le Store, sauf celles du système ; chaque défaut a son test | à faire |
| 6 | **Les mots** : 133 phrases visibles nomment Omarchy. | A | aucune ne demande à la personne de savoir ce qu'est Omarchy, en français ni en anglais | à faire |
| 7 | **L'installateur à notre nom** : textes, couleurs, erreurs, français. R12. | A | les captures sont vues en français et en anglais ; une erreur dit quoi faire ; aucun disque n'est touché avant la confirmation | à faire |
| 8 | **L'assistant de premier démarrage** (cahier § 6.10), avec son ADR. | A, puis P | il ne redemande rien de ce que l'installateur sait, se passe au clavier et avec le lecteur d'écran | à faire |
| 9 | **Les licences** (`docs/legal/licenses-audit.md` § 6) : sources, textes, droit de redistribuer chaque paquet. | A, puis P | chaque paquet de la liste a sa licence et sa source ; le propriétaire a décidé s'il prend un avis juridique | à faire |
| 10 | **La distribution** : l'hébergement, la signature, la page de téléchargement, et la demande aux mainteneurs d'Omarchy, dont les serveurs serviront nos utilisateurs. R12 pour la signature. | P, A | un fichier téléchargé se vérifie en suivant la page ; les mainteneurs ont répondu, ou notre miroir existe | à faire |
| 11 | **Les essais en machine virtuelle**, à chaque image : installer, redémarrer, mettre à jour, revenir à un instantané, remettre à neuf, refuser une clé abîmée, installer dans l'espace libre à côté d'un disque témoin. | A | tous passent sur l'image candidate | à faire |
| 12 | **Les vrais ordinateurs** (§ 5). | P | la porte de l'image est passée | à faire |

**L'ordre.** L'étape 1 d'abord : elle dit ce que coûtent les autres. Les étapes 2, 5, 6 et 9 n'ont pas besoin de l'image et avancent en même temps. Puis 3, 4, 7 et 8, dans cet ordre ; 10 à 12 ferment le lot.

**Avec le plan de la 1.0.** Les étapes 12 à 18 de [`1.0-plan.md`](1.0-plan.md) se font sur un ordinateur installé avec l'image, sinon elles seraient à refaire. Deux n'attendent pas : D1b (étape 13), dont les captures ne montrent rien de l'image,
et l'essai de `grassland` (étape 14). [`feuille-des-preuves.md`](feuille-des-preuves.md) est relue pour un ordinateur installé avec l'image avant l'étape 12 de la 1.0.

## 5. La porte de l'image

*Seuils proposés, à confirmer par le propriétaire.* Sur l'image candidate, avec de vrais ordinateurs :

- **trois ordinateurs** au moins : Intel, AMD, NVIDIA. Sur chacun : installation complète, Wi-Fi, son, veille, une mise à jour, un retour à un instantané ;
- **à côté de Windows** sur l'un d'eux : Windows démarre encore, ses fichiers sont intacts ;
- **aucune perte de données**, et aucun ordinateur qui ne démarre plus. Un seul cas arrête la sortie ;
- **trois personnes qui n'ont jamais installé Linux** y arrivent avec la page de téléchargement seule.

Un matériel qu'on n'a pas pu essayer est écrit dans les notes de version. **Une installation peut effacer un disque** : jamais sur un ordinateur dont les fichiers ne sont pas sauvegardés ailleurs, celui du propriétaire compris.

## 6. Ce qui attend le propriétaire

1. Confirmer ou changer : la session Omarchy en secours, Grassfield sur Omarchy pour les testeurs, les lignes ◦ du § 3, les seuils du § 5.
2. Créer `grassfieldhq/grassfield-iso`, un fork de `omacom/omarchy-iso` (étape 3).
3. Trouver un ordinateur AMD et un NVIDIA (déjà demandés pour la 1.0), et un avec Windows.
4. Choisir où héberger l'image : celle d'Omarchy pèse 6,45 Go.
5. Écrire aux mainteneurs d'Omarchy (étape 10).
6. Décider d'un avis juridique avant de distribuer l'image (étape 9).
