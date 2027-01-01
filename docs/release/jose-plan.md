# Le plan de José

**Le plan en vigueur du lot 14.** José est l'IA du système (Q-179), et le propriétaire veut tout ce plan **avant la 1.0** (Q-180, 30 décembre 2026). Ce document dit ce que
José fait déjà, ce que José devient, et dans quel ordre. Les règles restent celles du cahier § 6.15 et de l'ADR-0094. Chaque étape qui envoie ou lit quelque chose
de nouveau commence par un ADR et finit par une relecture de sécurité (R12). Les points du § 5 sont décidés.

## 1. Ce qui est décidé

| N° | Décision |
|---|---|
| Q-81 | Le modèle propose, seule la personne lance. |
| Q-82 | Une partie qui rate son seuil ou sa relecture de sécurité ne sort pas. |
| Q-178 | José peut s'appuyer sur les abonnements Claude et Codex de la personne. On prépare sans attendre les deux sociétés ; un refus désactive le service. |
| Q-179 | L'IA du système s'appelle José : un nom, pas un personnage. |
| Q-180 | Tout ce plan passe avant la 1.0. Q-82 vaut toujours : une étape qui rate est laissée de côté, la 1.0 ne l'attend pas. |
| Q-181 | José vit dans la barre de menus, et son panneau s'ouvre dessous. |
| Q-187 | Trois parties sont allumées sans avoir atteint 95 sur 100 (31 décembre) : Dire avec Claude ou Codex, agir dans les apps, les menus des autres apps. La relecture R12 a été faite le 31 décembre par des agents autres que l'auteur, pas par une personne (#304). |
| Q-192 | Deux fonds selon le cas (31 décembre) : du ndop là où elle est petite, rien là où elle est grande. Elle bouge quand il se passe quelque chose, jamais au repos (ADR-0128). |
| Q-195 | José a un visage et se dit « elle » (31 décembre) : un symbole dans la barre, un portrait dans son panneau, sa page dans Réglages (ADR-0128). Un visage, pas un personnage. |

**Ce qui ne change pas** : pas d'écoute permanente, donc pas de mot d'appel ; pas de lecture continue de l'écran ; la destination est écrite et le texte visible avant
l'envoi ; jamais de suppression, d'envoi de message (elle le prépare, la personne l'envoie : ADR-0127 D-8), de changement de réseau ni d'extinction ; rien ne tourne au repos (P1).

## 2. L'interface de José

Avant ce lot, tout se passait dans la Recherche. La fermer arrêtait la réponse, il n'y avait pas de question de suite, et la voix n'avait nulle part où montrer ce qu'elle avait compris.
José reçoit donc un endroit à elle (Q-181), dessiné dans le canevas « José, le panneau » :

- **Son symbole dans la barre de menus**, à droite, avec les éléments d'état : sa silhouette, à la place du mot depuis Q-195. Un clic ouvre le panneau, un autre le ferme. Réglages permet de
  l'enlever de la barre ; la touche marche toujours.
- **Un panneau, pas une app.** Il s'ouvre sous ce symbole, en Brume, son portrait en tête, et grandit vers le bas : la question reste en place pendant que la réponse arrive.
- **La ligne d'horizon est son signe** (Q-53). Elle suit la voix pendant l'écoute, avance pendant l'attente et se remplit quand la réponse est là. Un mot dit toujours
  l'état, sans première personne : « Écoute », « En attente d'une réponse… », « Rien n'a encore changé ».
- **Ce que le panneau montre** : la question, la réponse ou la liste d'actions, « Par Internet » quand le texte quitte l'ordinateur, puis les boutons (Copier, Coller, Exécuter, Tout annuler).
- **On peut travailler pendant qu'elle répond.** Le panneau se réduit dans la barre : la ligne avance sous le symbole, puis on lit « Réponse prête » à côté.
- **Une touche.** Un appui ouvre le panneau pour écrire ; la maintenir ouvre le micro, la relâcher le ferme. Rien ne part avant Entrée. C'est Super+Maj+Espace (Q-182).
- **La Recherche reste.** Ses lignes « Demander à José » et « Dire à José » ouvrent ce panneau au lieu de la vue de détail.

| Cas | Ce qui se passe |
|---|---|
| Une notification arrive, le panneau est ouvert | Les bannières se placent sous le panneau. Elles ne le couvrent jamais. |
| Plein écran, ou barre masquée | La touche ouvre le panneau au même endroit, sans faire venir la barre. Une réponse prête attend dans la barre, sans bannière. |
| Plusieurs écrans | Le panneau s'ouvre sur l'écran actif (R-4.2.7). Le symbole et son état sont dans toutes les barres. |
| Barre pleine | Le mot « réponse prête » tombe en premier ; le symbole et sa ligne restent. |
| Un autre menu de la barre s'ouvre | Le panneau se réduit et la réponse continue. |

**Pourquoi pas au-dessus du Dock**, la première idée : le Dock peut se masquer ou passer sur un côté, la réponse aurait poussé la question vers le haut, et le
panneau réduit aurait gardé une place à l'écran.

Ni orbe, ni dégradé, ni étincelle, et un visage qui ne bouge que s'il se passe quelque chose (Q-192). Mouvement réduit, contraste renforcé, clavier seul et lecteur d'écran sont dessinés en même temps.

**Ce que cela modifie** : l'ADR-0094 D-1 (« no chat application »), D-9 (une ligne dans la Recherche) et A4 (la question de suite). L'ADR-0123 le dit. Le cahier § 6.15 dit déjà où vit José.

## 3. Ce que José sait faire, et jusqu'où aller

Le propriétaire veut que José puisse aller aussi loin que l'assistant de macOS 27. La liste des besoins vient d'articles de presse, lus en extraits le 30 décembre ;
elle dit **quoi**, jamais **comment** : la forme et les limites sont celles de Grassfield.

| Besoin | José aujourd'hui | Ce qu'on ajoute | La limite |
|---|---|---|---|
| Poser une question | Oui, avec Ollama, Claude ou Codex | Le panneau | La destination est écrite |
| Continuer la conversation | Oui, en mémoire, dans son panneau | Rien de plus avant la 1.0 | Garder l'historique : au choix, 7 jours, sur l'ordinateur |
| Partir d'un texte sélectionné | Non, il faut le copier | Une touche, dans toutes les apps | Montré en entier avant l'envoi |
| Comprendre l'écran | Une zone que la personne dessine | La fenêtre active, à la demande | Une image à la fois, montrée avant |
| Agir sur le système | Apparence, son, Calme, Éclairage nocturne, médias, fenêtres, ouvrir une app | Claude et Codex pour Dire (Q-187) | Liste montrée avant, Tout annuler |
| Agir dans les apps | Non | Les commandes des apps Grassfield d'abord ; puis les menus des autres, avec le modèle de l'ordinateur (67 sur 100 ; Q-187) | Rien qui supprime ou envoie |
| Trouver un fichier et l'interroger | Oui, par contenu, date et type | Depuis Fichiers et la Visionneuse | Seuls les passages montrés partent |
| Parler | La dictée, avec Voxtype | Maintenir une touche et parler ; la dictée d'Omarchy 4.6 | La voix ne quitte pas l'ordinateur avec un outil local |
| Répondre à voix haute | Non | Une voix locale, éteinte d'origine | Une dépendance à choisir, donc un ADR |
| Enchaîner des actions | Une commande gardée, avec sa touche | Un déclencheur : une heure, un écran branché | Marche sans modèle |
| Connaître les affaires de la personne | Non | Messages, Mémos, Le Fil, sur demande ; l'agenda plus tard | Modèle de l'ordinateur seulement |
| Choisir qui répond | Oui | Dans Réglages › José, et nulle part ailleurs (Q-193) | Jamais de changement silencieux |
| Appeler José à la voix, sans touche | Non | Rien | Il faudrait un micro toujours ouvert |
| Retrouver ses conversations sur tous ses appareils | Non | Rien pour l'instant | Il faudrait un compte |

## 4. L'ordre

Une étape à la fois, sauf celles qui ne se touchent pas. **D'abord**, corriger, mesurer et dessiner :

| # | Étape | Finie quand | État |
|---|---|---|---|
| 1 | Demander répond tout de suite, et le bon modèle est pris (IA-01, IA-03, IA-04) | les essais jouent un modèle qui raisonne | fait ; reste la relecture R12 |
| 2 | José a son nom (Q-179) | la Recherche, Réglages et la page de confidentialité le disent | fait ; restent les captures |
| 3 | La dictée d'Omarchy 4.6 (IA-02) | une phrase dictée arrive dans la Recherche sur un Omarchy neuf | corrigé ; reste l'essai avec un micro, sur la machine du propriétaire |
| 4 | Claude et Codex mesurés pour « Dire à José » | 100 phrases par service, avec le temps de réponse, sur la machine du propriétaire | l'outil est prêt (`scripts/dev/say-score.sh claude` ou `codex`) ; reste à le lancer sur la machine du propriétaire. Allumés sans attendre la mesure (Q-187) |
| 5 | Le compte Codex choisi (IA-05), puis IA-06, IA-08, IA-09, IA-10 | chaque constat a son essai | fait, IA-07 compris (Q-185) ; IA-05 n'est pas essayé avec un vrai compte |
| 6 | La maquette du panneau : écrire, parler, attendre, répondre, proposer des actions, échouer | le propriétaire l'accepte, en clair et en sombre, à 1366 × 768 | place choisie (Q-181), et les huit états dessinés sous la barre ; restent le contraste renforcé et le mouvement réduit |

**Ensuite**, construire :

| # | Étape | Finie quand | État |
|---|---|---|---|
| 7 | **L'ADR et le socle** : ce que le § 2 modifie, puis le chemin commun entre les apps et le modèle, et chaque service qui s'éteint d'un seul endroit | un service éteint disparaît partout, et le reste marche | construit et essayé (`docs/specs/jose.md` § 3) ; reste la relecture R12 |
| 8a | **José dans la barre de menus** : son symbole, ses états, le réglage pour l'enlever | la barre tient à 1366 × 768 en français ; la ligne ne coûte rien au repos (P1) | construit ; reste à le voir sur un vrai écran |
| 8b | **Le panneau**, au clavier, avec les huit états de la maquette | 95 % des ouvertures en 300 ms, comme la Recherche (Q-166) ; lecteur d'écran, contraste renforcé et mouvement réduit essayés | construit, dessiné dans tous ses états en clair, en sombre, en français, en contraste renforcé, sans transparence, sans mouvement et avec le texte à 1,3 ; restent la vitesse et le lecteur d'écran sur une vraie session |
| 8c | **Réduire et reprendre** : la réponse continue, les bannières passent dessous, plein écran, plusieurs écrans | chaque cas du § 2 a son essai | construit ; plein écran et plusieurs écrans restent à voir sur une vraie session |
| 8d | **La question de suite**, en mémoire seulement | un bouton l'efface, et la fin de la session aussi ; les questions d'avant partent avec la nouvelle, et c'est écrit | construit et essayé |
| 9 | **Le texte sélectionné et la touche pour parler** | la liste des apps essayées est écrite, avec celles où cela ne marche pas | construit et essayé contre des outils factices (`docs/specs/jose.md` § 6) ; la liste des apps reste à faire sur une vraie session, et la relecture R12 |
| 10 | **Fichiers, la Visionneuse, le Terminal** : interroger, résumer, expliquer une erreur, écrire une commande sans la lancer | aucune commande n'est lancée sans la personne | construit et essayé contre des outils factices, Mémos compris (`docs/specs/jose.md` § 7) ; reste à le voir dans les vraies apps, et la relecture R12 |
| 11 | **Agir dans les apps Grassfield**, puis dans les menus des autres | 95 phrases sur 100, pour chaque modèle | construit et essayé (ouvrir un dossier, écrire un mémo, préparer une capture ; `docs/specs/say.md` § 6), et **allumé par le propriétaire** (Q-187) : Qwen 3.5 4B passe de justesse deux séries de 100 (95 et 96), puis tombe à 32 sur 40 avec des phrases neuves, plus indirectes. Les menus des autres apps aussi (67 sur 100). Reste la relecture R12 |
| 12 | **Les déclencheurs** | une automatisation se lit, se corrige et s'arrête | construit et essayé avec des heures données (`docs/specs/keep.md` § 4) ; reste une vraie mise en veille et un vrai écran |
| 13 | **La réponse à voix haute** | une voix française et une anglaise, locales | construit et essayé avec les vraies voix, sans haut-parleur (`docs/specs/jose.md` § 8) ; reste à l'écouter sur une vraie machine |
| 14 | **Les affaires de la personne** : Messages, Mémos, Le Fil, puis l'agenda | rien ne quitte l'ordinateur ; relecture de sécurité dédiée | construit et essayé contre un téléphone factice (`docs/specs/jose.md` § 9), éteint au départ. L'agenda n'est pas relié. Restent un vrai téléphone et la relecture R12 |

**Ce que cela coûte.** La 1.0 sort plus tard : la journée de preuve, les mesures de vitesse et les essais sur du matériel viennent après l'étape 14, ou après la dernière
étape gardée. L'agenda n'est pas lu par José : l'app Agenda (ADR-0113) est arrivée entre-temps, et l'y relier est un travail à part, avec sa relecture de sécurité.

## 5. Ce que le propriétaire a décidé (30 décembre)

| N° | Décision |
|---|---|
| Q-182 | La touche de José est Super+Maj+Espace. |
| Q-183 | Textes et documents peuvent aller à Claude et à Codex, après avoir été montrés en entier. |
| Q-184 | Messages, notifications et mémos ne vont qu'à un modèle de l'ordinateur. |
| Q-185 | Le modèle de l'ordinateur reçoit la consigne « réponds brièvement » (IA-07). |
| Q-186 | Aucune clé d'API dans Grassfield tant qu'Anthropic n'a pas répondu. |

Le détail technique est dans l'ADR-0123.

## 6. José à l'œuvre (1er janvier, Q-194)

Après un audit de ce que José sait faire (23 demandes de tous les jours sur 100) et de son allure, puis une maquette de vingt scènes, le propriétaire a demandé **tout, avant la 1.0**. Le détail est dans l'ADR-0127.

| # | Étape | Finie quand | État |
|---|---|---|---|
| 15 | **Ce qu'elle sait d'elle-même** : minuteurs, rappels, tâches, calculs, heure et dates, journée, météo, ce qui a été manqué, où est un réglage ; et ce qu'elle ne fait pas, dit tout de suite | chaque phrase a son essai, dans les deux langues | construit et essayé (`docs/specs/jose.md` § 11) |
| 16 | **Le panneau refait** : l'accueil, la conversation, une seule forme de réponse, la ligne qui devient collines | les 24 états dessinés, en clair, en sombre et en français | construit et essayé (§ 2, § 10) ; reste à le voir sur un vrai écran |
| 17 | **Retenir, Montrer, son foulard** | ce qu'elle retient se lit et s'oublie ligne par ligne | construit et essayé (§ 12) |
| 18 | **Au texte sélectionné** : expliquer, traduire, corriger mot par mot | rien n'est lu avant un geste | construit et essayé (§ 13) ; à voir dans une vraie session |
| 19 | **De partout** : près du Dock, ce qu'on dépose, ranger, prévenir, un message | le message ne part que par le bouton | près du Dock, le dépôt, les notes, la réponse dans la Recherche : construit et essayé (§ 14, § 4) ; le message, qui ne part que par son bouton : construit et essayé contre un faux téléphone (§ 11) |
| 20 | **Ce qu'un modèle écrit, dessiné** : montants comparés, addition refaite, tableau, durées qui lancent un minuteur, passage cité qui s'ouvre dans la Visionneuse | aucun mot ajouté ni retiré ; le total est refait par une règle | construit et essayé (`docs/specs/jose.md` § 10) |

## 7. Ce qui n'est pas vérifié

- Le détail de l'assistant de macOS 27 : des extraits d'articles, qui ne disent pas tous la même chose, et aucune page ouverte.
- Le texte sélectionné et la touche maintenue dans une vraie session Hyprland.
- Les étapes 15 à 20 ailleurs que sur un écran simulé, avec des outils factices : sa place près du Dock, un fichier déposé depuis une vraie app, le panneau Ouvrir, un message envoyé par un vrai téléphone, et ce qu'un vrai modèle corrige ou écrit.
- La relecture de sécurité (R12) des étapes 15 à 20 a été faite le 1er janvier par des agents autres que l'auteur, **pas par une personne** : 38 défauts (aucun critique, 5 graves, 12 moyens, 21 légers), corrigés le même jour, puis les corrections relues par un cinquième agent : 29 tenaient entièrement, 9 en partie, aucune n’avait échoué, et 11 défauts de plus (1 grave, 2 moyens, 8 légers), corrigés eux aussi ; une dernière relecture de ces corrections a encore trouvé 1 défaut moyen et 6 légers, réparés le jour même et que personne d’autre que l’auteur n’a relus (ADR-0127, « Security review »).
- La vitesse et la justesse de Claude et de Codex pour « Dire à José ».
