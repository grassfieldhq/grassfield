# La feuille des preuves

Pour le propriétaire de Grassfield, et pour toute personne qui l'aide. Rien ici ne demande d'écrire du code. La feuille couvre les étapes 12 à 15 de
`docs/release/1.0-plan.md` : ce que seule une vraie machine, un vrai téléphone ou de vraies personnes peuvent prouver.

**Comment s'en servir.** Une ligne à la fois, dans l'ordre que vous voulez, sauf la partie A qui vient en premier. Pour chaque ligne :

1. copiez la commande dans Terminal, ou faites le geste ;
2. comparez avec « Ce qu'il faut voir » ;
3. notez **oui**, **non** ou **pas pu**, avec vos mots, et copiez ce que la commande a écrit ;
4. collez vos notes dans une session de Claude Code ouverte sur le dépôt, avec cette phrase : « Voici des résultats de la feuille des preuves,
   archive-les et dis-moi ce qu'ils montrent. » L'agent les range dans `docs/testing/runs/` et met le plan à jour.

**Un « non » est un bon résultat** : il dit quoi corriger avant la 1.0. N'essayez pas de le réparer.

| Partie | Ce qu'elle prouve | Temps | Quand |
|---|---|---|---|
| [A](#a-préparer-une-seule-fois) | rien encore : elle prépare | 20 min | en premier |
| [B](#b-les-mesures) | la vitesse, la mémoire, la solidité | 1 h, deux fois ; puis une nuit | à chaque dernière candidate |
| [C](#c-les-défauts-graves-signalés) | les neuf défauts graves sont partis | 45 min | une fois |
| [D](#d-les-gestes-qui-demandent-du-matériel) | écrans, veille, verrouillage, disque, téléphones, empreinte | 2 h 30 | une fois |
| [E](#e-les-autres-défauts-corrigés) | les défauts moins graves sont partis | 1 h | une fois |
| [F](#f-le-test-à-laveugle-d1b) | personne ne prend Grassfield pour un Mac | 8 personnes, 10 min chacune | une fois |
| [G](#g-lessai-de-grassland) | une personne de Fedora s'en sort sans aide | 5 personnes, 1 h chacune | une fois |
| [H](#h-lécoute-avec-orca) | une personne aveugle peut s'en servir | 1 h 30 | une fois |
| [I](#i-ce-que-laudit-dusage-na-pas-pu-voir) | ce que l'audit du 29 décembre n'a pas pu essayer sans matériel | 2 h | une fois |
| [J](#j-ce-que-les-rc20-à-rc24-ont-apporté) | ce qui est arrivé depuis, et que seuls de faux appareils ou de faux comptes ont essayé | 3 h | une fois |

## A. Préparer, une seule fois

| # | Commande ou geste | Durée | Ce qu'il faut voir |
|---|---|---|---|
| A1 | Réglages › Général › Mise à jour : installez la candidate à prouver, puis **redémarrez**. | 10 min | Réglages › Général › À propos dit la version attendue |
| A2 | `sudo pacman -S --needed just git jq cmake ninja gtest wayland-protocols extra-cmake-modules qt6-tools hyprwayland-scanner libghostty-vt` | 2 min | la commande finit sans le mot `error` |
| A3 | `git clone https://github.com/grassfieldhq/grassfield.git ~/preuves` | 1 min | un dossier `preuves` dans votre dossier personnel |
| A4 | `cd ~/preuves && git checkout "v$(pacman -Q grassfield-desktop \| sed -E 's/.* ([0-9.]+)(rc[0-9]+)?-.*/\1-\2/; s/-$//')"` | 5 s | `HEAD is now at…`, avec la même version qu'en A1 |
| A5 | `cd ~/preuves && just plugin-build && for f in apps/*/build-direct.sh bridges/*/build-direct.sh; do bash "$f" \|\| echo "RATÉ : $f"; done` | 10 min | aucune ligne `RATÉ` |

Les commandes des autres parties se lancent toutes depuis ce dossier : commencez chaque Terminal par `cd ~/preuves`.

Celles qui parlent d'une **session imbriquée** ouvrent une petite fenêtre qui contient un deuxième bureau. Le vôtre n'est pas touché. Ne cliquez pas dedans.

## B. Les mesures

Faites B1 à B7 **deux fois** : branché sur secteur en profil Équilibré, puis débranché en Mode économie d'énergie. Fermez vos apps avant. Pour B2, ne touchez à rien.
Chaque commande finit par une ligne `gate-run:` avec son résultat : `PASS` (réussi), `FAIL` (raté) ou `NO VERDICT` (pas de réponse : il manque une mesure, ou le profil d'énergie n'est ni l'un ni l'autre ; la ligne dit pourquoi).

| # | Commande ou geste | Durée | Ce qu'il faut voir | Porte |
|---|---|---|---|---|
| B1 | Redémarrez, ouvrez votre session, attendez une minute, puis :<br>`curl -fsSL https://raw.githubusercontent.com/grassfieldhq/grassfield/main/scripts/gates/ten-minutes.py \| python3 -I -` | 5 min | `PASS` à la dernière ligne, et aucune limite n'a arrêté le shell | contrôle de dix minutes |
| B2 | `just gate p1 just gate-idle --real` puis ne touchez plus à rien | 10 min | `PASS` à la fin | P1 |
| B3 | `just gate p2 just gate-rss --real --baseline-mb 458` | 10 s | `PASS` | P2 |
| B4 | `just gate p3 just gate-frames --real all`. Quand la commande le demande, promenez le pointeur sur le Dock, puis agrandissez et réduisez la fenêtre par son bord, dix secondes à chaque fois. | 8 min | `PASS` pour chaque ligne | P3, P3s |
| B5 | Cherchez vingt fichiers différents dans la Recherche (Super+Espace), comme d'habitude, puis :<br>`just gate p4 just gate-search --real` | 5 min | `PASS`, ou `NO VERDICT` si votre dossier compte moins de 100 000 fichiers | P4 |
| B6 | `just gate p5 just gate-startup` | 5 s | `PASS` : 4 s au plus sur secteur, 6 s sur batterie. À lancer sans avoir branché ni débranché depuis la connexion | P5 |
| B7 | `kill -SEGV $(systemctl --user show -p MainPID --value grassfield-shell.service); sleep 8; just gate r1 scripts/gates/r1-restart.sh --journal`<br>La barre et le Dock disparaissent, puis reviennent. | 20 s | `PASS` : revenus en moins de 3 secondes, vos fenêtres toujours là | R1 |
| B8 | Le soir, sur secteur, veille automatique désactivée :<br>`scripts/dev/nested-up.sh && just gate c1 tests/compositor/soak.sh 28800; scripts/dev/nested-down.sh` | 8 h, la nuit | `PASS` | C1 |
| B9 | `just gate nested-search just gate-search --nested` | 5 min | `PASS` ou `NESTED, NOT VERIFIED` avec des temps sous 300 ms | P4 |
| B10 | `just gate a11y just gate-a11y` | 10 min | `PASS` : chaque bouton a un nom | A1 |
| B11 | `just gate decorations bash -c 'scripts/dev/nested-up.sh && tests/compositor/decorations.sh; r=$?; scripts/dev/nested-down.sh; exit $r'` | 5 min | aucune ligne `FAIL`, D13 et D14 comprises | GF-RQ-102 |
| B13 | `just gate connect-fr tests/visual/connect-pane.sh fr` | 5 min | aucune ligne `FAIL` | UC-12 |
| B14 | `just gate remplir bash -c 'scripts/dev/nested-up.sh && tests/compositor/zoom_fill.sh; r=$?; scripts/dev/nested-down.sh; exit $r'` | pas encore mesurée | aucune ligne `FAIL`, et `zoom_fill: PASS` à la fin | rc23 |
| B15 | `just gate goutte bash -c 'scripts/dev/nested-up.sh && tests/compositor/minimize.sh; r=$?; scripts/dev/nested-down.sh; exit $r'` | pas encore mesurée | aucune ligne `FAIL`, et `minimize: PASS` à la fin | rc24 |

**B12. Le processeur resté à 800 MHz.** Pendant que l'ordinateur vous paraît lent (sinon, à n'importe quel moment), collez ceci. La commande lit seulement ; elle fait
travailler un cœur cinq secondes et dit ce qui le retient. Refaites-la sur secteur puis sur batterie.

```bash
(timeout 6 sh -c 'while :; do :; done' & sleep 4
 powerprofilesctl get
 cd /sys/devices/system/cpu
 grep -H . cpu0/cpufreq/{scaling_driver,scaling_governor,energy_performance_preference,scaling_min_freq,scaling_max_freq,cpuinfo_max_freq,bios_limit} intel_pstate/{status,no_turbo,max_perf_pct,min_perf_pct} cpu0/thermal_throttle/*count amd_pstate/status 2>/dev/null
 echo "vitesses maintenant (kHz) :"; sort -n cpu*/cpufreq/scaling_cur_freq | uniq -c
 echo "températures (millièmes de degré) :"; grep -H . /sys/class/thermal/thermal_zone*/temp 2>/dev/null
 echo "chargeur et batterie :"; grep -H . /sys/class/power_supply/*/{online,status,capacity,power_now} 2>/dev/null
 echo "programmes qui règlent la vitesse :"; systemctl list-units --state=running --no-legend '*power*' '*tlp*' '*thermal*' '*cpufreq*' '*tuned*'
 echo "le noyau en dit :"; journalctl -k -b --no-pager | grep -iE 'throttl|prochot|cpufreq|pstate' | tail -5)
```

Ce qu'il faut voir : au moins un cœur nettement au-dessus de 800 000 kHz. Sinon, la ligne qui l'explique est dans ce que la commande a écrit : collez tout.

## C. Les défauts graves signalés

Sur votre session à vous, avec la version publiée. Le numéro est celui de `docs/testing/user-reported-regressions.md`.

| # | Geste | Durée | Ce qu'il faut voir |
|---|---|---|---|
| URR-001 | `systemctl --user --no-pager status grassfield-prompter grassfield-secrets-handover \| grep -E 'Active\|CAPABILITIES'`<br>Puis ouvrez une app qui garde un mot de passe (Sanaga, un compte de messagerie). | 3 min | aucun `failed`, aucun `CAPABILITIES` ; la feuille de mot de passe de Grassfield apparaît si l'app en demande un |
| URR-010 | Fichiers : regardez « Emplacements » dans la barre latérale, puis cliquez un autre disque ou une clé USB. | 2 min | le disque est dans la liste et s'ouvre |
| URR-020 | Apps : clic droit sur une app dont vous n'avez pas besoin › Désinstaller…, et confirmez. | 3 min | l'app part d'Apps et du Dock |
| URR-021 | Avec un ou deux écrans externes : mettez en veille, attendez une minute, réveillez. **Dix fois.** | 20 min | chaque écran se rallume, à chaque fois, sans rien débrancher |
| URR-027 | Avec un deuxième écran : agrandissez une fenêtre, puis envoyez-la sur l'autre écran (depuis la vue d'ensemble, puis en la glissant par sa barre). | 3 min | sa barre de titre n'est jamais sous la barre des menus |
| URR-045 | Google Meet dans Chrome ou Chromium, seul dans une réunion : Présenter › Tout l'écran, choisissez l'écran, Partager. Puis avec une fenêtre. | 5 min | une seule demande de Grassfield, et Meet montre l'écran en moins de 2 secondes. S'il reste blanc : laissez-le ainsi et lancez `grassfield-report` |
| URR-048 | Grassfield Notes : copiez un passage, collez-le dans la note, puis dans Fichiers (nom d'un dossier) ; et dans l'autre sens. | 2 min | le texte arrive, dans les deux sens |
| URR-069 | Posez le pointeur au milieu de l'écran, ouvrez la Recherche, tapez un nom, appuyez sur Entrée **sans toucher la souris**. Trois fois. | 1 min | c'est la première ligne qui s'ouvre, pas celle sous le pointeur |
| URR-076 | Sur batterie en Mode économie d'énergie, une demi-journée de travail ordinaire. | une demi-journée | vous n'attendez plus après un clic. Si oui : dans quelle app, à quelle heure |

## D. Les gestes qui demandent du matériel

### Un deuxième écran (20 min)

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| D1 | Branchez l'écran, session ouverte. | il s'allume ; fond d'écran, barre et icônes y sont en 5 secondes |
| D2 | Mettez-y trois fenêtres, puis débranchez-le. | les trois fenêtres viennent sur l'écran qui reste, visibles en entier |
| D3 | Rebranchez-le. | elles y retournent, à leur place |
| D4 | Réglages › Écrans : passez l'un des deux à 125 %. | les textes sont nets sur les deux ; le Dock et la barre ont la même matière |
| D5 | Fermez le capot avec l'écran externe branché, puis rouvrez. | le travail continue sur l'externe ; rien ne reste noir à la réouverture |

### L'écran verrouillé (30 min)

| # | Commande ou geste | Ce qu'il faut voir |
|---|---|---|
| D6 | `just gate verrou just test-security-nested` (session imbriquée, 10 min) | aucune ligne `FAIL` : le verrou tient quand le shell est tué (L1), et rien de l'écran ne se voit dessous (L4) |
| D7 | `scripts/dev/nested-up.sh && just gate verrou-mdp tests/security/l2_wrong_password.sh; scripts/dev/nested-down.sh`<br>Trois faux mots de passe, tapés par la commande. Ne la relancez pas avant 15 minutes : votre vrai mot de passe serait bloqué. | aucune ligne `FAIL` (L2) |
| D8 | Votre vraie session : verrouillez, tapez un faux mot de passe, puis le bon. | « Mot de passe incorrect » et le champ se vide ; puis votre bureau, tel quel |
| D9 | Lancez une musique, recevez une notification, puis verrouillez. | l'écran verrouillé ne montre ni le texte d'un message ni une fenêtre |
| D10 | Verrouillez, attendez que l'écran s'éteigne, mettez en veille, réveillez. | l'écran verrouillé revient, jamais le bureau, même un instant |
| D11 | `journalctl --user -b --no-pager \| grep -E 'ShaderEffect\|parent to a window'` | rien. S'il y a des lignes, collez-les (GF-RQ-404) |

### Sauvegarder et restaurer, avec un vrai disque externe (45 min)

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| D12 | Réglages › Sauvegardes › Choisir un emplacement… : le disque. Enregistrez la fiche de récupération **ailleurs que sur ce disque et cet ordinateur**. | « Dernière sauvegarde : … » avec l'heure |
| D13 | Créez `essai.txt` sur le bureau avec le mot « un », Sauvegarder maintenant ; écrivez « deux » à la place, Sauvegarder maintenant ; supprimez le fichier et videz la corbeille. | deux sauvegardes de plus |
| D14 | Restaurer… : ramenez `essai.txt` de la première, puis de la deuxième. | « un », puis « deux » ; rien d'autre n'a changé |
| D15 | Débranchez le disque **pendant** une sauvegarde, puis rebranchez-le. | un message clair ; la sauvegarde suivante réussit |
| D16 | Sur un **autre** ordinateur ou une autre session : Réglages › Sauvegardes, donnez le disque et la fiche, restaurez dans un dossier. | vos fichiers sont là, sans l'ordinateur d'origine |

### Un téléphone Android (30 min)

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| D17 | Réglages › Connect › Ajouter un téléphone…, suivez la feuille sans autre aide. La première fois, refusez sur le téléphone ; puis recommencez et acceptez. | le code reste affiché jusqu'à la réponse, et le refus est dit ; puis jumelé en moins de 5 minutes, le même code des deux côtés |
| D18 | Envoyez une photo dans chaque sens. | elle arrive entière, avec son nom. En haut de l'écran, l'envoi se montre comme fini ; pour une petite photo, il peut dire « Son arrivée n'est pas confirmée » : regardez sur le téléphone |
| D19 | Recevez un SMS et un message WhatsApp ; répondez depuis la notification. | la réponse part et l'autre personne la reçoit |
| D20 | Copiez du texte ici, collez-le sur le téléphone. Copiez-en sur le téléphone, envoyez-le depuis son app KDE Connect (Envoyer le presse-papiers), collez-le ici. | le texte arrive dans les deux sens |
| D21 | Faites sonner le téléphone depuis sa feuille ; recommencez avec le téléphone éteint. Recevez un appel ; répondez ici, puis au téléphone ; coupez le micro ; essayez avec un casque et avec de la musique en route. | il sonne ; éteint, la feuille dit pourquoi elle n'a pas pu ; le son est bon des deux côtés, sans écho ; la musique reprend après |
| D22 | Éloignez-vous avec le téléphone, revenez ; changez de Wi-Fi ; mettez l'ordinateur en veille et réveillez-le. | il se reconnecte seul en une minute |
| D23 | Déplacez le pointeur de l'ordinateur depuis le téléphone (pavé tactile). | le pointeur suit |

### Un iPhone (20 min)

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| D24 | Réglages › Connect › Ajouter un iPhone…, suivez la feuille. | l'ordinateur est dans la liste Bluetooth de l'iPhone ; le même code des deux côtés |
| D25 | Recevez une notification, puis un SMS et un iMessage ; répondez-y ici. | la réponse part ; un groupe et une adresse e-mail marchent aussi |
| D26 | Recevez un appel et répondez ici. Sortez de la pièce, revenez. | comme D21 et D22 |

### Deux ordinateurs et un lecteur d'empreintes, si vous en avez

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| D27 | Deux ordinateurs Grassfield jumelés : passez le pointeur de l'un à l'autre, puis ramenez-le avec la touche indiquée. Refaites-le avec l'autre en veille. | le pointeur passe et revient ; il n'est jamais perdu |
| D28 | Réglages › Empreinte et clé : enregistrez un doigt, verrouillez, déverrouillez avec lui, puis avec un autre doigt. | le bon doigt ouvre, l'autre non, et le mot de passe marche toujours (A11-57) |

## E. Les autres défauts corrigés

Aucun n'empêchait de travailler. Cochez seulement ce que vous pouvez essayer.

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| URR-002, 058, 070 | Ouvrez Réglages et ne bougez plus. Clic droit sur une app dans Apps. Dock masqué automatiquement : retirez-en une app. | la barre de défilement disparaît ; un menu s'ouvre ; le Dock se cache de nouveau |
| URR-003, 008, 049, 050 | Aperçu : ouvrez une image, une vidéo, un fichier `.md` ; glissez la fenêtre par sa barre. | le titre est entier ; la vidéo démarre ; le texte est mis en forme ; la fenêtre bouge |
| URR-004, 052 | Écran à 125 %, icônes teintées. | une seule tuile par icône ; la même matière sur chaque Dock |
| URR-005, 015, 034 | Réglages › Fond d'écran : une photo à vous ; avec deux écrans, une par écran. | la photo est acceptée ; la page dit quel écran change |
| URR-006, 007 | Clic droit sur le bureau du deuxième écran, juste après l'avoir branché. | le menu s'ouvre ; les icônes sont visibles |
| URR-011, 012, 013, 039, 040, 041, 042 | Fichiers : boutons Précédent et Suivant de la souris ; glisser depuis les colonnes ; copier un gros dossier ; « Ajouter à la barre latérale » ; flèches après Précédent ; clic droit sur un nom très long ; Ctrl+X puis Ctrl+V. | tout répond ; la copie dit combien il reste ; le menu garde une largeur normale |
| URR-014, 023, 024, 051 | Réglages › Écrans : changez l'écran principal ; mettez 100 %. Réglages › Bureau et Dock : masquer le Dock. | le Dock change d'écran ; l'échelle choisie s'applique ; le réglage vaut pour tous les écrans |
| URR-016 | Deux dispositions de clavier : Ctrl+Espace, puis verrouillez et recommencez. | la disposition change partout, l'écran verrouillé compris |
| URR-017, 035 | Cliquez l'icône de l'app au premier plan ; quittez une app qui n'est pas gardée dans le Dock. | la fenêtre se range ; Réglages dit pourquoi l'app récente reste, et comment l'ôter |
| URR-018, 028, 029, 031, 032, 066, 068, 071 | Ouvrez Firefox, Chrome, une app GTK, Telegram, Claude Desktop. | une seule barre de titre, les boutons de Grassfield, à gauche, sans trait dessous |
| URR-019 | Un ordinateur sans batterie : Réglages › Énergie. | la page existe et choisit le profil |
| URR-022 | Chronométrez un réveil, du geste à l'écran verrouillé. | moins de 3 secondes ; notez le temps |
| URR-025, 026, 030, 074, 075 | Agrandissez une fenêtre et passez-la sur un écran plus petit ; glissez-en une contre la barre ; glissez un onglet de Chrome contre un bord ; ouvrez une app ; passez d'une fenêtre flottante au plein écran et revenez. | la fenêtre tient dans l'écran ; elle suit le pointeur ; l'onglet se range ; rien ne s'étire ; le plein écran est devant |
| URR-033, 072 | Deux écrans, une fenêtre sur un seul ; une app avec une icône sombre dans la barre. | la même barre partout ; l'icône se lit |
| URR-036, 037, 038, 057, 061 | Super+Maj+3 et 4, sur le pavé numérique aussi ; capturez une fenêtre recouverte par une autre. | l'image est dans Images › Captures d'écran ; elle montre la fenêtre seule |
| URR-043, 053, 055, 056 | Réglages › Apps par défaut : changez l'app des documents, puis le terminal ; dans Fichiers, ouvrez un terminal dans un dossier. | le bon programme s'ouvre |
| URR-044 | Comme URR-045. | une seule demande |
| URR-046, 047 | Juste après la connexion, « Ouvrir » dans LibreOffice, puis dans une app Qt. | le panneau de Grassfield, sans attendre |
| URR-054 | Videz la corbeille avec sa fenêtre ouverte. | elle se vide aussitôt |
| URR-059, 060, 073 | À propos ; le premier mémo d'une session neuve ; la météo. | le bon système ; le texte entier ; la bonne unité |
| URR-062, 064, 065, 067 | La touche de dictée ; un émoji dans Chromium ; Réglages rapides ouverts, passez sur un autre élément de la barre ; Réglages › clé de sécurité. | chacun fait ce qu'il dit ; le panneau reste ouvert |
| URR-063 | Une fenêtre agrandie, puis la vue d'ensemble. | aucune place vide |

## F. Le test à l'aveugle (D1b)

Les règles sont dans `docs/testing/d1-protocol.md`. Il faut **huit personnes, dont quatre sur Mac**, qui n'ont jamais vu Grassfield. Dix minutes chacune.

| # | Commande ou geste | Durée | Ce qu'il faut voir |
|---|---|---|---|
| F1 | `tests/visual/d1b.sh` (session imbriquée ; ne touchez à rien) | 5 min | la dernière ligne donne une page à ouvrir, et aucune ligne `NOT TAKEN` |
| F2 | Ouvrez `~/preuves/.dev/d1b/montrer.html` dans un navigateur, en plein écran (F11). | 1 min | « Personne 1 » |
| F3 | Pour chaque personne : dites la phrase affichée, rien d'autre, et cliquez à sa place. La page montre, chronomètre et note. | 10 min | elle demande la personne suivante |
| F4 | Après la dernière, « Voir les résultats », copiez le texte. | 1 min | **7 sur 8** disent « pas un Mac », **6 sur 8** reconnaissent Grassfield |

Le jeu à montrer est `sombre-horizon`. Les trois autres (clair, Dock en étagère) se montrent à d'autres personnes, si vous en avez.

## G. L'essai de `grassland`

Les règles sont dans `docs/testing/grassland-trial.md`. Il faut **cinq personnes qui se servent de Fedora**, un ordinateur qui n'est pas le vôtre, et la revue
de sécurité du programme `grassland` faite avant.

| # | Geste | Durée | Ce qu'il faut voir |
|---|---|---|---|
| G1 | Imprimez `docs/testing/grassland-trial-cards.html` (Ctrl+P) : une carte dans la langue de la personne et une fiche par personne. | 5 min | trois pages |
| G2 | Préparez l'ordinateur comme le dit « Before » dans les règles, et gardez-en un instantané. | 30 min | GIMP est là, `cowsay` non, une mise à jour attend. Faites vous-même la tâche 8 une fois, puis revenez à l'instantané : `grassland switch gimp --to flathub` doit être accepté |
| G3 | Pour chaque personne : revenez à l'instantané, lisez la phrase de la fiche, donnez la carte, taisez-vous, remplissez la fiche. | 1 h | — |
| G4 | À la fin : `history > ~/personne-N.txt`, et gardez le fichier. | 1 min | **quatre sur cinq** font les huit tâches, et personne n'a tapé `pacman`, `yay` ni `flatpak` |

## H. L'écoute avec Orca

Écran éteint ou yeux fermés si vous le pouvez ; mieux, avec une personne aveugle. Réglages › Accessibilité › Lecteur d'écran › Installer…, puis Super+F5.
Pour chaque ligne, notez ce qui n'est **pas dit**, ce qui est dit **deux fois**, et l'endroit d'où vous n'avez pas pu **sortir**.

| # | Au clavier seul | Ce qu'il faut entendre |
|---|---|---|
| H1 | Verrouillez, puis ouvrez votre session. | le champ du mot de passe, et une erreur si vous vous trompez |
| H2 | La barre des menus : parcourez-la, ouvrez un menu, refermez-le. | le nom de chaque menu et de chaque commande, son raccourci, si elle est grisée |
| H3 | Le Dock : parcourez-le, ouvrez une app. | le nom, et si l'app est ouverte |
| H4 | La Recherche : cherchez une app, un fichier, un calcul. | le nombre de résultats, puis chaque ligne choisie |
| H5 | Apps, puis la vue d'ensemble. | chaque app ; chaque bureau et chaque fenêtre |
| H6 | Réglages rapides et le Fil. | chaque réglage avec son état ; chaque notification avec son app |
| H7 | Réglages : la liste des pages, puis trois pages. | chaque interrupteur, menu et curseur, avec sa valeur |
| H8 | Fichiers : ouvrez un dossier, renommez, copiez, supprimez, annulez. | chaque élément, et ce qui vient d'être fait |
| H9 | Aperçu, Mémos, Messages, Activité, Capture, Store, Terminal : ouvrez, faites une chose, fermez. | le titre, les boutons, le contenu |
| H10 | Une demande de mot de passe d'administrateur (installez une app). | qui demande, pour quoi, et le champ |

**Niveaux** : *bloquant*, impossible de finir ; *grave*, il faut deviner ; *gênant*, on s'en sort. Un seul bloquant se corrige avant la 1.0.

## I. Ce que l'audit d'usage n'a pas pu voir

L'audit du 29 décembre (`docs/testing/usage-audit-2026-12-29.md`) a été fait sans Hyprland, sans carte graphique et sans matériel. Voici ce qui lui a manqué et
que les parties B à H ne couvrent pas. Prenez un groupe à la fois ; les commandes ne changent rien d'autre que ce qui est dit.

### Terminal et `grassland` (30 min)

| # | Commande ou geste | Ce qu'il faut voir |
|---|---|---|
| I1 | Super+Alt+Entrée. Puis Super+W pendant que `sleep 60` tourne. | le terminal s'ouvre ; avant de fermer, il demande et nomme `sleep` |
| I2 | Depuis Fichiers, ouvrez un texte dans nvim, écrivez un mot, fermez la fenêtre avec sa croix. | une question avant de fermer |
| I3 | Réglages › Mises à jour, quand Omarchy en a une : pendant qu'elle tourne dans le terminal, cliquez la croix, puis Annuler. À la fin (« Done! »), la croix de nouveau. | la première fois il demande, et la mise à jour continue ; la seconde, il se ferme aussitôt |
| I4 | `sleep 500 &` dans un terminal, puis le menu Grassfield › Éteindre… | la question nomme `sleep` ; Annuler |
| I5 | Dans le menu d'Omarchy, ouvrez le son, le Bluetooth, puis le Wi-Fi. Pour ceux qui s'ouvrent dans un terminal, cliquez la croix. | notez s'il demande avant de fermer, et le nom écrit dans la question |
| I6 | `echo https://example.org`, puis Ctrl+clic sur l'adresse. Glissez un fichier depuis Fichiers dans le terminal. | le navigateur s'ouvre ; le chemin du fichier s'écrit |
| I7 | La barre des menus : Fichier, Édition, Présentation, Volets. Une lettre avec accent mort (^ puis e). Le défilement au pavé tactile. | les menus répondent ; « ê » ; le défilement est lisse |
| I8 | `grassland install cowsay`, `grassland remove cowsay`, puis `grassland history undo last` | le mot de passe est demandé une fois par commande ; `cowsay` revient |
| I9 | Un jour où des mises à jour attendent : `grassland upgrade` | la fenêtre du mot de passe est annoncée en entier ; à la fin, il dit s'il faut redémarrer |
| I10 | `grassland install --from-repo=flathub org.gnome.Calculator`, puis `grassland history undo last` | la seconde commande dit que cela vient de Flathub, et la commande qui l'enlève |
| I11 | Tab après `grassland ins` et `grassland install fire`, dans bash, puis dans fish ou zsh si vous en avez un. | le mot se complète |

### Connect et Sauvegardes (30 min)

| # | Commande ou geste | Ce qu'il faut voir |
|---|---|---|
| I12 | Envoyez deux fois la même photo du téléphone. Puis une vidéo, en coupant le Wi-Fi du téléphone à la moitié. | deux fichiers, aucun perdu ; pour la vidéo, un message qui dit qu'elle n'est pas arrivée, et rien à moitié dans Téléchargements |
| I13 | Le téléphone sur le Wi-Fi des invités, puis Réglages › Connect › Ajouter une adresse… | l'appareil est trouvé, ou la feuille dit pourquoi non |
| I14 | Le partage du presse-papiers activé : copiez ici, collez sur le téléphone ; verrouillez, envoyez le presse-papiers du téléphone, déverrouillez, collez ici. | le premier texte arrive ; le second n'est jamais montré sur l'écran verrouillé |
| I15 | Fermez la demande du mot de passe sans répondre en activant Connect. Puis : `pkexec true; echo $?`, fermez-la aussi. | aucun message d'erreur dans Réglages ; notez le nombre écrit |
| I16 | Mettez en veille pendant une première sauvegarde de plusieurs Go, réveillez. Recommencez en fermant la session. | la sauvegarde reprend ou recommence seule ; la ligne de l'emplacement dit la vérité |
| I17 | Ouvrez une session sans taper le mot de passe (empreinte), attendez une heure, puis `journalctl --user -b -u 'app-org.grassfield.Settings@backup.service' --no-pager \| tail` | une sauvegarde faite, ou une notification qui dit d'ouvrir le Coffre |
| I18 | Ouvrez le Coffre, supprimez ce qui concerne les sauvegardes. Réglages › Sauvegardes › Utiliser des sauvegardes existantes… : le même disque et votre fiche. | le Coffre retrouve la clé ; la sauvegarde suivante réussit |
| I19 | Si un deuxième disque s'ouvre dans votre dossier personnel : Réglages › Sauvegardes › Dossiers exclus. | ce disque est nommé comme non sauvegardé ; un volume à part de votre disque (btrfs), si vous en avez un dans votre dossier, l'est aussi |
| I20 | Réglages, au clavier seul : Tab dans Sauvegardes, puis dans Son. | un anneau de 3 pixels autour de ce qui est choisi |

### Fenêtres, outils et clavier (30 min)

| # | Commande ou geste | Ce qu'il faut voir |
|---|---|---|
| I21 | Réglages › Fenêtres › Modifier les dispositions… : faites-en une, glissez un trait, enregistrez-la, rangez trois fenêtres dedans, changez-la, puis supprimez-la. | les fenêtres suivent le changement ; elles restent en place à la suppression |
| I22 | Glissez une barre de titre avec Maj tenue ; puis tenez la fenêtre sous la barre des menus, et tapez Échap. | la disposition se montre ; Échap annule |
| I23 | Super+Ctrl+O, puis Super+Ctrl+P. | les fenêtres se rangent ; une carte nomme la disposition |
| I24 | Garder au premier plan, la miniature d'une fenêtre, une mise en place enregistrée puis rouverte avec une app fermée. | chacune fait ce qu'elle dit |
| I25 | La pipette et la règle sur une photo ; Super+Maj+2 sur une image qui contient du texte. | la couleur, la mesure et le texte sont dans le presse-papiers |
| I26 | Réglages › Recherche : activez l'historique du presse-papiers. Copiez un texte, puis un mot de passe de votre gestionnaire. Super+Ctrl+V. | le texte y est ; **le mot de passe n'y est pas** |
| I27 | Rester éveillé pendant une heure, sur batterie. | l'écran ne se verrouille pas ; après l'heure, il se verrouille de nouveau |
| I28 | Réglages › Clavier : changez un raccourci, échangez Alt et Super, donnez un autre rôle à Verr. maj. Remettez tout. | chaque changement marche aussitôt ; « Tout remettre » demande avant |
| I29 | Dans la feuille d'un raccourci, tapez Super+Ctrl+Q. | refusé, avec le nom de ce qui le tient ; l'écran ne se verrouille pas |

### Demander, Dire et Agir (30 min, avec Ollama ou un abonnement)

| # | Commande ou geste | Ce qu'il faut voir |
|---|---|---|
| I30 | Avec Ollama : `scripts/dev/say-score.sh qwen3.5:4b` | le nombre d'ordres compris, en français et en anglais ; collez-le |
| I31 | « mets Fichiers à gauche », Exécuter, puis Annuler. « baisse le son », puis Annuler. | la liste d'abord, l'action, puis le retour |
| I32 | Avec un compte Claude ou ChatGPT : activez-le dans Réglages › Recherche, posez une question de deux lignes, Envoyer, puis Arrêter. Puis `systemctl --user list-units 'grassfield-ask-*'` | la question entière s'affiche d'abord, avec la destination, et rien ne part avant Envoyer ; à la fin, aucune ligne |
| I33 | `tests/shell/ask_agent_box.sh` | aucune ligne `FAIL` |
| I34 | Réglages › Agents : reliez votre agent, demandez-lui de passer en sombre, puis arrêtez-le depuis En cours dans la barre. Refaites-le et verrouillez l'écran. | il demande avant le premier changement ; après Arrêter ou le verrouillage, il est refusé |

## J. Ce que les rc20 à rc24 ont apporté

Tout cela a été essayé avec de faux téléphones, de faux comptes, ou dans une machine virtuelle sans carte graphique. Prenez un groupe à la fois, et passez les lignes dont
vous n'avez pas le matériel : notez « pas pu ». Une ligne dit entre parenthèses la candidate qu'il faut au moins.

### Fenêtres, Dock et barre des menus (30 min)

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| J1 | Réglages › Bureau et Dock : masquez le Dock. Agrandissez une fenêtre, affichez le Dock, puis masquez-le de nouveau. (rc23) | la fenêtre s'arrête au-dessus du Dock, puis reprend sa place, sans y toucher |
| J2 | Ouvrez une app depuis le Dock, réduisez-la, rappelez-la, fermez-la. Dix fois sur secteur, puis dix fois sur batterie en Mode économie d'énergie. (rc24) | le mouvement est lisse, ne fait jamais attendre, et rien ne reste à l'écran après lui. Sinon, dites à quel moment |
| J3 | Recherche : « minuteur 2 min ». Cliquez l'élément qui vient dans la barre, mettez en pause, reprenez, attendez la fin. Refaites-le pendant une musique. (rc24) | la capsule s'ouvre sur place ; les commandes répondent ; elle s'en va quand il n'y a plus rien |
| J4 | Glissez deux fichiers depuis Fichiers sur la barre des menus (« Posez ici pour garder »). Reprenez-les de la capsule dans un autre dossier, puis recommencez en les envoyant à votre téléphone. (rc24) | ils arrivent entiers ; ceux de départ n'ont pas bougé |
| J5 | Glissez une fenêtre contre le côté d'une autre, lâchez. Déplacez les deux par l'onglet, changez la disposition, réduisez, rappelez, puis tirez sur l'une. (rc24) | elles se joignent, bougent et reviennent ensemble ; celle qu'on tire redevient libre |
| J6 | J2 et J5 avec un deuxième écran, puis avec un écran à 125 %. (rc24) | la même chose, sans trait ni décalage |
| J7 | Une app avec trois fenêtres : Super+Q, puis Annuler ; puis Super+Q et acceptez. (rc22) | une seule question ; Annuler garde tout |
| J8 | Regardez Réglages, Fichiers, une app GTK et une app Qt d'un autre projet, à 100 % puis à 125 %. Si vous lisez l'arabe, l'hébreu, le grec ou le russe, une page dans cette langue. (rc22) | la même police partout, nette, sans lettre manquante ni texte coupé |

### Le téléphone et le téléviseur (45 min)

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| J9 | Dans Firefox, puis Chromium, puis un autre navigateur : menu Fenêtre › Continuer sur « votre téléphone ». Refaites-le dans une fenêtre privée. (rc20) | la page s'ouvre sur le téléphone ; la page privée reste ici, et c'est dit |
| J10 | Recherche : « appeler » et le nom d'un contact. Puis Appeler dans Messages. Puis l'app Téléphone, avec un numéro tapé. (rc21) | le téléphone appelle ; la voix passe par l'ordinateur ; l'appel est dans la barre. Rien ne part sans que vous l'ayez demandé |
| J11 | Recherche : « Utiliser mon téléphone comme caméra ». Suivez le panneau avec un Android, puis un iPhone, et choisissez cette caméra dans Google Meet. (rc21) | l'image est fluide ; l'arrêt se fait des deux côtés ; verrouiller l'écran l'arrête |
| J12 | Recherche : « Numériser avec mon téléphone ». Deux pages, puis envoyez. (rc21) | un PDF lisible de deux pages dans Téléchargements |
| J13 | Réglages › Écrans › Écran sans fil, avec un vrai téléviseur : Étendre, une vidéo avec le son ; déconnectez ; Recopier. Éteignez le téléviseur pendant la connexion. (rc21) | l'image et le son y vont ; à la fin, les fenêtres reviennent ici. Notez la marque et le modèle |

### L'ordinateur et la journée (30 min)

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| J14 | Réglages › Batterie › Capot fermé : essayez « Mettre en veille » et « Rester allumé », sur batterie, puis sur secteur. (rc21) | l'ordinateur fait ce qui est choisi ; la session est verrouillée à la réouverture, à chaque fois |
| J15 | Branchez le chargeur, batterie sous 80 %, et ouvrez le menu de la batterie. (rc21) | « En charge : … W ». Notez le nombre et la puissance écrite sur le chargeur |
| J16 | Réglages › Profils : faites un profil Travail avec un Dock à lui et votre réseau Wi-Fi. Activez-le, désactivez-le ; puis changez de réseau et revenez. (rc21) | tout change d'un coup, tout revient ; il s'active seul sur ce réseau |
| J17 | Réglages › Agenda : ajoutez un vrai compte (Google, iCloud, Outlook ou Nextcloud). Attendez un événement du jour. (rc21) | les événements du jour sont justes, à la bonne heure ; le rappel vient avant ; rien n'a changé dans le compte |
| J18 | Ouvrez Le Fil le matin, puis après 18 h. (rc21) | Le point du jour dit vrai : événements, tâches, météo, puis demain |
| J19 | Laissez la session ouverte une journée avec Claude ou Codex en marche, puis regardez l'usage des agents dans la barre. (rc21) | les limites affichées sont celles du service, et la barre ne s'arrête jamais |

### Mots de passe (45 min)

Gardez un autre moyen d'entrer sur chaque site avant d'essayer.

| # | Geste | Ce qu'il faut voir |
|---|---|---|
| J20 | Mots de passe › Clés d'accès : activez-les pour les navigateurs. Créez une clé sur un vrai site dans Chromium, connectez-vous avec elle dans Firefox. Mettez à jour, redémarrez, recommencez. (rc22) | la demande de Grassfield nomme le bon site ; la connexion réussit, avant et après le redémarrage |
| J21 | Sur un vrai site, activez la connexion avec un code : Mots de passe › Nouveau code à usage unique…, l'image du QR code. Déconnectez-vous, reconnectez-vous. (rc22) | le site accepte le code |
| J22 | Google Authenticator : exportez vos comptes, prenez son QR code en photo avec un autre appareil, puis Nouveau code à usage unique… et cette image. **Supprimez ensuite la photo partout, corbeille comprise** : elle contient vos clés. (rc22) | chaque compte est dans la liste avant l'ajout, et les deux apps montrent le même code au même moment |
| J23 | Fichier › Entre vos appareils… : un fichier dans un dossier Nextcloud ou Syncthing, joint depuis un deuxième ordinateur. Ajoutez, changez, renommez et supprimez un identifiant d'essai de chaque côté ; ouvrez le fichier avec une app KeePass du téléphone. (rc24) | chaque changement arrive de l'autre côté, le dernier l'emporte, aucun autre identifiant ne bouge. Essayez d'abord avec des identifiants inventés |

### José (30 min, avec Ollama ou un abonnement)

| # | Commande ou geste | Ce qu'il faut voir |
|---|---|---|
| J24 | `scripts/dev/say-score.sh claude`, puis `scripts/dev/say-score.sh codex` (ceux que vous avez). Cent questions partent vers le service et comptent dans votre abonnement. (rc22) | le nombre d'ordres compris ; collez-le |
| J25 | Maintenez Super+Maj+Espace, parlez, relâchez, relisez, puis Entrée. (rc22) | vos mots s'écrivent dans le champ ; rien ne part avant Entrée |
| J26 | Sélectionnez du texte dans Fichiers, Terminal, Mémos, Firefox, Chromium et LibreOffice, et ouvrez José chaque fois par sa touche (Super+Maj+Espace), pas par la barre. (rc22) | le texte choisi est montré avant l'envoi. Notez les apps où il manque |
| J27 | Réglages › Recherche › José : activez « Lire les réponses à voix haute », puis « Ce que José peut consulter ». Posez une question sur un de vos mémos. (rc22) | la voix se comprend ; Échap l'arrête ; la réponse vient d'un modèle de cet ordinateur |

### Un appel qui fait planter (URR-077)

| # | Commande | Ce qu'il faut voir |
|---|---|---|
| J28 | Pendant un appel Google Meet qui va mal, dans Terminal :<br>`curl -fsSL https://raw.githubusercontent.com/grassfieldhq/grassfield/main/scripts/gates/heavy-load.py \| python3 -I -` | collez tout, et dites ce que vous voyez à ce moment : une image figée, le navigateur qui se ferme, ou tout l'ordinateur qui s'arrête |
