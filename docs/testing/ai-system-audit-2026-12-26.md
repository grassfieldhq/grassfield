# Audit : l'IA comme composant du système, avec les modèles de l'utilisateur

| | |
|---|---|
| **Date** | 26 décembre 2026 |
| **Version auditée** | `1.0.0-rc14` (`72387083`) |
| **Demande** | Auditer la possibilité de faire de l'IA un composant intégré du système, en utilisant ce que l'utilisateur a déjà : Codex, Claude Code, Ollama. |
| **Référentiel** | `docs/cahier-des-charges.md` v2.0, ADR-0067 (palette et modèle local), ADR-0045 (capacités d'Omarchy), ADR-0052 et ADR-0074 (activités en cours), `docs/specs/security.md` |
| **Langue** | Français : document de travail pour le propriétaire, comme `ui-audit-2026-12-09.md`. |
| **Statut** | Constat et recommandation. Aucun code n'est modifié. Une ADR est nécessaire avant toute ligne de code (`CLAUDE.md` § 5). |

---

## 1. Verdict

**Oui, c'est faisable avec les trois, sans nouveau service permanent ni nouvelle dépendance obligatoire.** Trois choses
sont à savoir avant de commencer.

1. **Une décision du propriétaire l'interdit aujourd'hui pour Codex et Claude Code.** La décision D-net (ADR-0067,
   23 novembre) dit : rien ne quitte la machine, pas d'IA dans le cloud. Le cahier (§ 6.6) conserve ce périmètre. Ollama
   entre dans ce cadre ; Codex et Claude Code, avec leurs modèles habituels, non.
2. **Les trois ne sont pas interchangeables.** Ollama est un modèle : Grassfield décide de chaque octet envoyé. Codex et
   Claude Code sont des agents : ils ajoutent leur propre contexte, ont des outils et lisent des fichiers.
3. **Il y a deux intégrations, pas une.** Le système peut *demander* quelque chose à un modèle. Un agent peut aussi *agir*
   sur le système. La seconde est la plus originale, et la plus simple au regard des conditions d'Anthropic (§ 4.2).

| Voie | Technique | Règles du projet | Conditions du fournisseur | Avis |
|---|---|---|---|---|
| Demander à Ollama | prête à moitié | déjà décidée | rien à signaler | **À faire en premier** |
| Les agents de l'utilisateur agissent sur Grassfield (MCP) | prouvée ici | ADR et revue de sécurité | usage normal de l'agent | **À faire en deuxième** |
| Demander à Claude Code depuis la Recherche | prouvée ici | D-net à modifier | **zone grise, avis juridique** | Après les deux décisions |
| Demander à Codex depuis la Recherche | prouvée ici, moins étanche | D-net à modifier | voie prévue pour l'open source, à confirmer | Après Claude Code |

---

## 2. Ce qui existe déjà dans le dépôt

L'ADR-0067 a prévu une IA locale en sept tranches (A1 à A7). Une seule est construite, et rien n'est visible à l'écran.

| Élément | État réel |
|---|---|
| Détection d'Ollama (`shell/search/LocalModel.js`, tranche A1) | Écrite et testée, mais **aucun fichier du shell ne l'importe** |
| Réglages `search.localModel.*` (activé, modèle, conversations) | Dans le schéma et le service Settings ; **aucun code ne les lit**, aucune page de Réglages ne les montre |
| Commandes IA de l'utilisateur (`aiCommands` de `commands.json`) | Stockage et validation écrits ; rien ne les affiche ni ne les exécute |
| Textes à trous (`Placeholders.js`, tranche T1) | Écrit, non importé |
| Panneau de détail pour une réponse longue (P11) et lignes de secours sans résultat (P14) | **Non construits** ; la première réponse affichée en dépend |
| Catalogue de commandes (`Commands.js`, `BuiltinCommands.js`) | **Construit et branché** : son, média, apparence, corbeille, fenêtres, Wi-Fi, Calme, Éclairage nocturne |
| Exécution confinée (`grassfield-script-run`) | Moitié externe seulement ; l'étape de confinement refuse tout, volontairement |
| Capsule « En cours » et `grassfield-ongoing run` | Construits : une commande longue s'affiche dans la barre avec un bouton Arrêter |
| Dictée | Déjà une IA locale : `voxtype`, par les commandes d'Omarchy |

**Vérifié pendant l'audit.** `LocalModel.js` n'avait jamais été essayé contre un vrai Ollama (la spec le notait). Contre
Ollama 0.40.26, avec un petit modèle factice :
- il trouve le serveur et le modèle, et refuse un serveur tenu par un autre utilisateur ;
- la réponse arrive bien ligne par ligne, comme la tranche A2 le suppose ;
- `/api/tags` donne aussi un champ `capabilities`, utile pour écarter les modèles qui ne savent pas converser.

**Piège à traiter dans A2** : sur une machine sans IPv6, `/proc/net/tcp6` n'existe pas. L'enveloppe QML doit alors passer un
texte vide. Si elle passe « erreur de lecture », Ollama est déclaré absent à tort.

---

## 3. Ce que chaque outil envoie vraiment

L'ADR-0067 (D-4) pose une règle nette : la requête contient le texte tapé, et rien d'autre. Je l'ai confrontée aux outils en les
branchant sur un faux serveur local, avec le message « Bonjour CANARI » (14 caractères).

| | Ollama | Claude Code 2.1.358 | Codex 0.180.0 |
|---|---|---|---|
| Nature | modèle, API HTTP locale | agent | agent |
| Requête par défaut | le texte seul | ≈ 50 Ko, 12 outils | ≈ 42 Ko, 8 outils |
| Requête la plus bridée | le texte seul | ≈ 2 Ko, **aucun outil** | ≈ 26 Ko, **deux outils restent** |
| Ajouts impossibles à retirer | aucun | dossier de travail, shell, version du système, date, identifiant d'appareil | les mêmes types de données, plus le fuseau horaire |
| Lecture de fichiers une fois bridé | non | non | `view_image` reste proposé au modèle |
| Fichier d'instructions du dossier courant | sans objet | chargé selon la documentation ; non observé ici | **`AGENTS.md` envoyé**, observé |
| Temps ajouté par lancement | nul | ≈ 0,1 s | ≈ 0,2 s |
| Mémoire par lancement | celle du serveur | ≈ 135 Mo | ≈ 145 Mo |
| Connexion vérifiable sans lire ses secrets | sans objet | `claude auth status` (JSON) | `codex login status` (code de sortie) |

Ce qu'il faut en retenir :
- **La règle D-4 ne peut pas tenir telle quelle avec un agent.** Il faut la réécrire : « le texte tapé, plus le contexte
  technique de l'agent, dit clairement ».
- **Le mode minimal de Claude Code (`--bare`, ≈ 1 Ko) exclut l'abonnement.** Il exige une clé API. Avec l'abonnement, le
  mode à utiliser est `--restricted --tools "" --strict-mcp-config --no-session-persistence`.
- **Le compte qui paie doit être affiché.** En mode non interactif, une variable `ANTHROPIC_API_KEY` oubliée passe avant
  l'abonnement et facture à l'usage. La commande doit partir avec un environnement choisi, et Réglages doit montrer le compte.
- **Les portes de performance ne sont pas menacées.** Rien ne tourne au repos (P1), et ces processus vivraient hors du shell
  (P2). La mémoire d'un modèle Ollama, elle, peut atteindre plusieurs Go et reste chargée 5 minutes : à dire dans Réglages.

---

## 4. Les obstacles

### 4.1 La décision D-net (bloquant pour Codex et Claude Code)

Je ne l'ai pas contournée : elle se tranche, elle ne s'interprète pas. Deux précisions utiles.

- **L'exception existe déjà pour les scripts et les liens** (Q-2) : le réseau est permis « sur ton choix ». Étendre ce principe à
  l'IA serait cohérent.
- **Un agent peut aussi tourner en local.** Codex a une option `--oss --local-provider ollama`. Ollama 0.40.26 répond aux
  formats d'Anthropic et d'OpenAI (`/v1/messages`, `/v1/responses`). D-net n'interdit donc pas les agents, seulement leurs
  modèles distants. La qualité dépendra du modèle et de la machine ; je ne l'ai pas mesurée.

### 4.2 Les conditions d'utilisation (à faire lire par un juriste)

**Anthropic.** Deux textes se répondent :
- La page juridique de Claude Code interdit aux développeurs tiers de proposer la connexion Claude.ai, ou « to route requests
  through Free, Pro, Max, or Ultra plan credentials on behalf of their users ». Elle précise que cela n'empêche pas une
  personne de se connecter « to the unmodified Claude Code binary with their own Claude subscription ».
- L'article d'aide (mis à jour le 30 octobre 2026) dit que `claude -p` et les apps tierces consomment « pour l'instant » les
  limites de l'abonnement. Un changement annoncé pour juin 2026 est en pause.

Ma lecture, à confirmer :

| Usage | Risque |
|---|---|
| L'utilisateur branche Grassfield dans *son* Claude Code (MCP) | Faible : c'est l'usage normal de l'outil |
| Grassfield ouvre Claude Code dans le terminal | Faible : binaire non modifié |
| La Recherche de Grassfield appelle `claude -p` avec l'abonnement | **Incertain** : une interface tierce achemine la demande |
| Même chose avec la clé API de l'utilisateur | Faible |

Le nom « Claude Code » ne peut pas servir de nom de fonction. Dans un menu d'agents, « Claude » est admis.

**OpenAI.** « Sign in with ChatGPT » permet à une app open source d'utiliser le forfait ChatGPT de la personne. Les apps payantes
ou hébergées passent par une demande d'accès. Je n'ai lu que des extraits de ces pages (domaine non accessible ici). Le
serveur `codex app-server` est encore marqué « experimental » par sa propre aide.

### 4.3 Omarchy 4.6 a pris de l'avance

D'après son manuel (extraits seulement, non vérifié sur une machine), Omarchy 4.6 apporte un agent par défaut
(`omarchy default agent <nom>`), un panneau d'agents et des modèles locaux servis sur `127.0.0.1:11435` avec une clé.

- **Réutiliser, ne pas refaire** (ADR-0045, OC-0) : l'agent par défaut doit venir d'Omarchy, pas d'un réglage Grassfield en double.
- **Notre détecteur ne regarde que le port 11434.** Il ne verrait pas les modèles locaux d'Omarchy.
- **Le panneau d'agents appartient au shell d'Omarchy**, que la session Grassfield ne lance pas. Le raccourci
  Ctrl-Super-X est d'ailleurs la Dictée chez nous et ce panneau chez eux.
- **Préalable** : le dépôt n'a pas encore de verrou pour la 4.6 (`docs/upstream/` s'arrête à la 4.5.0).

---

## 5. Architecture recommandée

```
 DEMANDER : le système interroge un modèle          AGIR : un agent pilote le système

 Recherche › « Demander »                            Claude Code / Codex, lancés par l'utilisateur
      │  texte montré avant l'envoi                        │  protocole MCP
      ├── Ollama : HTTP local, dans le shell               ▼
      └── agent  : grassfield-ask (processus          grassfield-mcp (processus lancé par l'agent)
                   court, sans outil, hors du shell)       │  IPC du shell, liste fermée de commandes
      ▼                                                    ▼
 Panneau de détail : texte brut,                     Catalogue de commandes existant,
 Copier, Coller, Arrêter                             confirmation affichée par Grassfield
```

**Demander.** Une seule ligne dans la Recherche, une seule réponse en texte brut. Le fournisseur est interchangeable parce que
le contrat est minimal : un texte entre, un texte sort.
- Ollama reste en HTTP direct, comme prévu par D-4.
- Un agent passe par une petite commande, `grassfield-ask` (Python, bibliothèque standard, comme les autres). Elle lance le
  binaire de l'utilisateur dans une unité systemd temporaire, dans un dossier vide, avec le texte sur l'entrée standard.

**Agir.** Grassfield fournit un serveur MCP. L'utilisateur l'ajoute à son agent, puis lui dit « passe en sombre et range ces
fenêtres ». J'ai testé le principe avec un serveur factice en Python standard :
- Claude Code et Codex voient tous deux les commandes exposées ;
- Claude Code **refuse par défaut** une commande qui modifie quelque chose, et ne l'exécute que si elle est autorisée.

C'est là que Grassfield a un avantage : il possède le Dock, les fenêtres, les bureaux et les réglages. Aucune app d'IA ne les a.

**À ne pas construire :**
- un service d'IA permanent, ou une app de discussion séparée ;
- un stockage de clés, ou une lecture de `~/.claude/.credentials.json` et `~/.codex/auth.json` ;
- une lecture automatique de l'écran, des titres de fenêtres ou de l'historique du presse-papiers ;
- quoi que ce soit dans `shell/security/` ;
- un adaptateur ACP (protocole commun aux agents) pour l'instant : celui de Claude impose Node 22 et le SDK d'Anthropic.

---

## 6. Risques et garde-fous

| Risque | Garde-fou |
|---|---|
| Un texte privé part dans le cloud par inadvertance | Désactivé par défaut, activé fournisseur par fournisseur. Le texte exact et la destination sont montrés **avant** l'envoi, en mots (« Sur cet ordinateur », « Envoyé à Anthropic »), jamais par la couleur seule |
| Un document piégé donne des ordres à l'agent | « Demander » n'a aucun outil. « Agir » passe par une liste fermée, et **Grassfield confirme lui-même** : l'utilisateur a pu tout autoriser dans son agent |
| `claude -p` ne demande pas si un dossier est de confiance et exécute ses crochets | Dossier vide et privé, `--restricted`, aucun serveur MCP |
| Le texte apparaît dans la liste des processus | Entrée standard, jamais en argument |
| Les agents gardent l'historique sur le disque | `--no-session-persistence` pour Claude Code, `--ephemeral` pour Codex |
| La session se verrouille pendant une réponse | Arrêt de l'unité, comme pour les scripts |
| Une option change dans une nouvelle version | Sonde au premier usage ; option inconnue : la ligne disparaît, avec une entrée au journal |
| Codex garde deux outils une fois bridé | Codex arrive en dernier dans « Demander », avec un essai dédié de `view_image` |

**Commandes ouvertes à un agent.** Proposition :
- **Lecture** : apparence, son, Calme, Wi-Fi. Sans les titres de fenêtres, qui nomment des documents.
- **Réversible** : apparence, volume, média, Calme, Éclairage nocturne, disposition des fenêtres.
- **Jamais** : vider la corbeille, alimentation, Wi-Fi et mode Avion, scripts, liens, presse-papiers, menus des apps.

`docs/specs/security.md` affirme aujourd'hui qu'aucune fonction IPC n'exécute de commande. « Agir » change cette phrase : revue
de sécurité obligatoire.

---

## 7. Plan proposé

| Étape | Contenu | Dépend de |
|---|---|---|
| **0** | ADR-0094 (deux voies, D-net révisée ou non, règle D-4 réécrite) ; question Anthropic et OpenAI ajoutée au dossier juridique D1c ; verrou Omarchy 4.6 | décisions du § 8 |
| **1** | Panneau de détail (P11), puis « Demander » avec Ollama (A2), page de Réglages (E4), lignes de secours (P14, A3) | rien : D-net l'autorise déjà ; revue de sécurité d'A2 (ADR-0067) |
| **2** | Commandes sur un texte : Résumer, Améliorer, Traduire, Expliquer (A6), avec le texte montré avant l'envoi | étape 1 |
| **3** | `grassfield-mcp` en lecture, puis les commandes réversibles avec confirmation | ADR, revue de sécurité |
| **4** | `grassfield-ask` : Claude Code, puis Codex | D-net révisée, avis juridique |
| **5** | Dans les apps : texte reconnu dans la Visionneuse, réécriture dans Mémos ; « Expliquer ce rapport » pour `grassfield-report`, en local uniquement | étapes 2 et 4 |

**Déjà possible, sans code** : `grassfield-ongoing run --title "Codex" -- codex exec "…"` devrait montrer une tâche d'agent dans la
barre de menus, avec son bouton Arrêter. D'après l'ADR-0052 ; non essayé ici, faute de session.

**Pour la 1.0** : je recommande de ne rien y ajouter. La 1.0 attend D1b et D1c, et une fonction de plus rouvrirait la revue de
sécurité et la revue juridique. Seule la question juridique gagne à partir maintenant, avec le dossier D1c.

**Forme.** Le nom est un verbe, « Demander » (EN « Ask »), déjà proche de l'ADR-0067. Pas d'étincelles, pas de dégradé arc-en-ciel,
pas de personnage : une ligne de la Recherche, la Brume, et la ligne d'horizon pour l'attente (Q-53).

---

## 8. Décisions attendues du propriétaire

> **Réponses du 26 décembre 2026** : IA-1 **oui**, IA-2 **oui**, IA-3 **avant la 1.0** (contre la recommandation ci-dessous).
> Elles sont inscrites au cahier (Q-77 à Q-79, lot 13) et mises en forme dans l'ADR-0094. IA-4 et IA-5 n'ont pas reçu de
> réponse : l'ADR-0094 (D-9) suit la recommandation, par délégation. Le reste de ce rapport est laissé tel qu'il a été rendu.

| N° | Question | Recommandation |
|---|---|---|
| IA-1 | D-net : garder « rien ne quitte la machine », ou autoriser un modèle distant ? | **Autoriser sur choix explicite**, comme Q-2 pour les scripts : désactivé par défaut, destination affichée à chaque envoi |
| IA-2 | Un agent peut-il agir sur le système ? | **Oui**, liste fermée, confirmation par Grassfield ; lecture seule d'abord |
| IA-3 | Avant ou après la 1.0 ? | **Après**, sauf la question juridique |
| IA-4 | Qui choisit l'agent par défaut ? | **Omarchy** quand sa commande existe ; sinon le seul agent connecté, sinon Réglages |
| IA-5 | Nom de la fonction | **Demander / Ask** |

Si IA-1 reste « non », les étapes 0 à 3 gardent leur sens et l'étape 4 disparaît. À l'étape 3, l'agent est celui de
l'utilisateur et parle à son propre fournisseur : le peu que Grassfield lui répond partirait donc aussi dans le cloud. L'ADR
devra le dire.

---

## 9. Méthode et limites

**Mesuré ici**, dans un conteneur cloud et non sur la machine cible : contenu des requêtes, outils proposés, temps et mémoire
de lancement (faux serveur local, clé factice) ; détection et flux d'un vrai Ollama ; commandes MCP avec les deux agents.

**Non vérifié :**
- une vraie réponse de Codex, et Claude Code bridé avec un abonnement ;
- l'exécution d'une commande MCP par Codex (seule sa présence dans la liste a été vue) ;
- tout ce qui concerne Omarchy 4.6, et les pages d'OpenAI : extraits de recherche seulement ;
- la qualité des réponses d'un modèle local, et sa mémoire réelle ;
- le rendu : aucune surface n'a été dessinée, `just check` et `just test` n'ont pas été lancés (document seul).

**Incident.** Pour observer l'état « non connecté », j'ai lancé `claude -p hi` avec un environnement vidé et un dossier personnel
vide. L'outil a quand même trouvé l'identifiant de la session cloud et fait un appel réel (coût estimé par l'outil : 0,028 $).
Leçon pour la conception : ne jamais supposer qu'un agent est déconnecté, toujours lire son état avant le premier envoi.

**Sources** (lues le 26 décembre 2026) :
- Anthropic : [conditions de Claude Code](https://code.claude.com/docs/en/legal-and-compliance),
  [mode non interactif](https://code.claude.com/docs/en/headless),
  [authentification](https://code.claude.com/docs/en/authentication),
  [Agent SDK et noms autorisés](https://code.claude.com/docs/en/agent-sdk/overview),
  [forfait et `claude -p`](https://support.claude.com/en/articles/15036540-use-the-claude-agent-sdk-with-your-claude-plan)
- OpenAI, extraits : [Sign in with ChatGPT](https://developers.openai.com/siwc),
  [app-server avec un forfait ChatGPT](https://developers.openai.com/siwc/token-sharing-open-source/codex-app-server)
- Omarchy, extraits : [manuel, page AI](https://omarchy.org/manual/ai/)
- Ollama, extraits : [`/api/tags`](https://docs.ollama.com/api/tags.md), [modèles cloud](https://docs.ollama.com/cloud)
- ACP : dépendances du paquet npm `@agentclientprotocol/claude-agent-acp` 0.119.2
