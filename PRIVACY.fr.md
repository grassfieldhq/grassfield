# Confidentialité

Ce que Grassfield envoie, à qui, et ce qu'il garde sur votre ordinateur. Dernière modification le 1er janvier 2027, pour la version 1.0.0.

Grassfield n'a ni compte, ni publicité, ni statistiques d'usage, et n'envoie aucun rapport de plantage de lui-même. C'est un logiciel libre :
ce qui est écrit ici se vérifie dans son code source.

Grassfield est publié par Chapdel KAMGA. Pour une question ou une demande sur vos données : contact@grassfield.site.

Quand un programme demande quelque chose à un serveur, ce serveur voit votre adresse IP. C'est vrai de chaque ligne ci-dessous qui nomme
un site.

## Envoyé sans que vous le demandiez

Ces services sont actifs à l'installation. Chacun peut être désactivé, sauf mention contraire.

- **Mises à jour.** Grassfield demande à packages.grassfield.site quelles versions existent, toutes les six heures et quand vous ouvrez la
  page. L'adresse demandée nomme votre canal de mise à jour et le type de votre processeur. Pendant une sortie progressive, elle nomme aussi
  un groupe sur vingt, tiré au hasard sur votre ordinateur, qui dit quand une mise à jour vous parvient ; ce groupe ne se désactive pas
  séparément de la recherche. Les listes d'Arch Linux et d'Omarchy sont demandées aux serveurs que votre système utilise déjà. Pour
  désactiver : Réglages > Général > Mises à jour.
- **Pochettes d'album.** Quand un lecteur désigne une pochette par une adresse web, Grassfield la prend sur ce site. Pour désactiver :
  Réglages > Confidentialité et sécurité > Pochettes d'album depuis Internet.
- **Le Store.** À l'ouverture, il prend sa liste d'apps sur packages.grassfield.site et sur les serveurs de votre système. `grassland`,
  son équivalent dans le terminal, prend aussi cette liste sur les serveurs de votre système, une fois Flathub activé. La fiche d'une
  app prend ses captures à l'adresse que l'app indique, souvent un autre site. Pour désactiver les captures : les réglages du Store.

packages.grassfield.site est servi par Cloudflare, qui peut garder des journaux techniques de connexion selon ses propres règles. Le
programme qui y répond ne tient aucun journal.

## Envoyé seulement si vous l'activez, ou quand vous le demandez

- **Météo et horloge mondiale** : le lieu, ou votre adresse IP si vous n'avez pas donné de lieu, à wttr.in. José de même, une fois,
  chaque fois que vous lui demandez la météo, avec le lieu que vous dites ou celui du widget Météo, et à aucun autre moment.
- **Image du jour** : Wikimedia Commons ou la NASA voient quelle image est demandée.
- **Rechercher sur le web** : les mots tapés, au moteur de recherche de votre navigateur, ou à DuckDuckGo s'il n'en indique aucun.
- **Demander à José, avec Claude ou Codex** : une fois que vous l'avez choisi dans Réglages > José, et jusqu'à ce que vous y choisissiez autre chose, tout ce que vous lui demandez : les mots tapés, à Anthropic ou à OpenAI, par le programme de cette société installé sur votre
  ordinateur et avec votre propre compte. Les questions d'avant de la même conversation partent avec eux, avec leurs réponses, quand elles
  étaient allées à cette même société. Un texte que vous lui donnez avec une question ne part qu'après vous
  avoir été montré en entier. Quand vous lui dites de faire quelque chose, votre phrase part avec la liste de ce qu'elle sait faire, et rien de votre
  ordinateur. Ce programme ajoute des informations sur votre système et un numéro qui identifie votre installation. Rien n'y part avant que vous
  ayez choisi ce service dans Réglages : à l'installation, José répond sur votre ordinateur, et elle ne passe jamais d'elle-même de là à un service. Son panneau et la Recherche disent « Par Internet » quand un service répond. Vos mémos,
  vos messages et vos notifications, une image de l'écran, votre journée et les menus de vos apps n'y vont jamais, quel que soit votre choix. Leurs propres règles de confidentialité s'appliquent.
- **Demander à José, avec Ollama** : cela reste sur votre ordinateur. Si un autre de vos programmes répond à la place d'Ollama, comme un tunnel
  SSH vers un autre ordinateur, la question passe par lui : José nomme alors ce programme avant que vous demandiez.
- **Usage des agents** : toutes les quinze minutes, un programme d'Omarchy demande à chaque service d'IA que vous utilisez ce qui reste de
  votre abonnement. Pour cela, il lit les identifiants et les clés que les outils de ces services gardent sur votre ordinateur, et envoie
  chacun à son propre service.
- **Agents** : ce qu'un agent que vous connectez lit de votre session part chez la société qui fait tourner son modèle.
- **Flathub** : les noms des apps que vous consultez ou que vous en avez installées. **L'AUR** : les mots cherchés, et les noms des paquets
  installés hors des dépôts.
- **Sauvegardes** : vos fichiers, chiffrés, vers l'emplacement que vous avez choisi.
- **Agenda** : votre nom d'utilisateur et votre mot de passe au serveur de calendriers que vous avez ajouté (pour iCloud, aussi au serveur
  numéroté vers lequel il renvoie), ou l'adresse que vous avez donnée au site qui l'héberge, toutes les demi-heures tant qu'il y a un compte,
  et quand vous le demandez. Le site d'une adresse peut renvoyer vers un autre : il est suivi sur Internet, jamais vers une adresse d'un
  réseau auquel votre ordinateur est relié. Si votre ordinateur passe par un proxy, c'est lui qui trouve où mène le nom d'un site. Rien n'est
  changé dans vos calendriers.
- **Écran sans fil** : l'image de l'écran que vous avez choisi, au téléviseur que vous avez choisi, par votre réseau local et nulle part
  ailleurs, jusqu'à ce que vous le déconnectiez. Avec Google Cast, tout le son de votre ordinateur y va aussi, quelle que soit l'app qui le
  joue, appels compris ; avec AirPlay, le son reste sur votre ordinateur. Tant que son panneau est ouvert, votre réseau est interrogé pour
  trouver les téléviseurs. Avec AirPlay, le téléviseur reçoit le nom de votre ordinateur, qu'il demande un code ou non ; s'il en demande un,
  le programme qui lui parle garde l'appairage sur votre ordinateur.
- **Répondre dans WhatsApp Web ou Messenger** : ouvre ce site ; l'adresse de WhatsApp contient le numéro de téléphone de votre contact.
- **Micrologiciels et vérification du réseau** : les services que votre système utilise pour cela (les serveurs de fwupd,
  ping.archlinux.org).
- **Le script d'installation** : packages.grassfield.site et keys.openpgp.org, pour la clé de signature.

## Gardé sur votre ordinateur

Rien de cette liste n'est envoyé à Grassfield. Ces fichiers appartiennent à votre compte ; Grassfield ne les chiffre pas lui-même.

- **Ce que José fait d'elle-même** : un minuteur, un rappel, une tâche, un calcul, votre journée, ce que vous avez manqué, l'endroit d'un réglage. Elle lit votre phrase avec des règles,
  sur cet ordinateur : aucun modèle ni aucun service ne la reçoit, et votre agenda, vos tâches et vos notifications sont lus là où ils sont. Un minuteur, un rappel ou une tâche est gardé comme quand vous le créez vous-même.
- **Ce que vous dites à José de retenir** (« retiens que ma sœur s'appelle Awa ») : ces phrases, et aucune autre, dans un fichier que seul votre compte lit et qui n'est pas chiffré. Elle refuse un mot de passe, un code PIN, un numéro de carte et une clé
  quand elle les reconnaît : ce qui ne dit pas que c'est un secret est gardé comme le reste.
  Elles accompagnent vos questions vers un modèle de cet ordinateur, jamais vers un service sur Internet. Réglages > José les montre toutes, et en oublie une ou toutes. Si ce fichier n'a pas
  pu être lu un jour, il est mis de côté près de lui (`jose-kept.json.bak`), et supprimé dès que plus rien n'est retenu.
- **Ce que vous dites à José** : jamais sur le disque, sauf ce que vous lui dites de retenir. La conversation reste en mémoire jusqu'à ce que vous en commenciez une autre ou que votre
  session se termine. Une note sous son symbole peut montrer les premiers mots de votre question une fois la réponse prête : en mémoire aussi, jamais sur l'écran verrouillé.
- **Le texte que vous avez sélectionné** : lu quand vous appuyez sur la touche de José, ou sur l'un de ses boutons à côté du texte dans les Mémos, Messages et la Visionneuse, et à aucun autre moment.
  Il reste en mémoire. Rien n'en va à un modèle avant que vous appuyiez sur un bouton ou posiez une question ; un service sur Internet ne le reçoit qu'une fois que José vous l'a montré en entier et que vous avez choisi
  Envoyer. Réglages > José retire ces boutons. Un texte qu'un gestionnaire de mots de passe marque comme secret n'est pas lu,
  et rien n'est lu tant qu'un gestionnaire de mots de passe que Grassfield connaît est devant. Si l'un d'eux a été devant depuis sa dernière lecture, le texte suivant peut en venir : José ne le prend pas d'elle-même,
  et il ne va qu'à un modèle de cet ordinateur.
- **Demander à José… dans Fichiers, la Visionneuse, le Terminal et les Mémos** : lui donne le fichier ou le texte sélectionné. De même un fichier que vous déposez sur elle, ou que vous choisissez pour elle. Sans rien de
  sélectionné, elle reçoit le mémo entier dans les Mémos, ce qu'a répondu la dernière commande dans le Terminal, et le fichier ouvert dans la Visionneuse. Son panneau dit ce qu'elle a reçu, et rien ne part avant votre question.
  Un fichier est lu sur cet ordinateur ; ni son nom ni son emplacement ne sont donnés à un modèle. Un texte qu'elle reçoit quand les Mémos ou Messages sont devant ne va qu'à un modèle de cet ordinateur, et cela reste vrai
  quand elle revoit ce même texte au-dessus d'une autre app. **Ce qu'elle ne peut pas savoir** : où un texte a été sélectionné. Si vous en sélectionnez un dans les Mémos ou dans Messages, puis ouvrez José pour la première
  fois au-dessus d'une autre app, c'est un texte comme un autre : un service que vous avez choisi peut le recevoir, une fois qu'elle vous l'a montré en entier et que vous avez choisi Envoyer.
- **Les menus de l'app au premier plan** : quand vous dites à José de faire une chose qu'elle n'a pas dans sa liste, les noms de ces menus, où peuvent se trouver ceux de vos documents, partent avec votre phrase vers le modèle
  de cet ordinateur, et vers lui seul. Jamais vers un service sur internet, ni par un autre programme. Rien n'en est gardé.
- **Un message que vous demandez à José d'écrire** : elle cherche la personne dans les contacts que votre téléphone a donnés, et montre le message avec le numéro. Il ne part que lorsque vous appuyez sur Envoyer : votre téléphone l'envoie, comme
  depuis Messages. Aucun modèle et aucun service ne le reçoit, et José n'en garde rien une fois la conversation finie.
- **Un mémo que vous demandez à José d'écrire** : va d'elle aux Mémos sur cet ordinateur, et y est gardé comme les autres.
- **Une commande que vous gardez** : son nom, ce qu'elle fait, et l'heure ou l'écran qu'elle attend quand elle se lance toute seule. Aucun modèle
  n'est interrogé quand elle se lance.
- **Vos mémos, messages et notifications** : José n'y cherche que si vous le permettez, un interrupteur pour chacun, éteint au départ, et seulement quand vous choisissez Mes affaires dans son panneau. Ils sont lus sur cet ordinateur, à ce
  moment-là. Les passages qui ont les mots de votre question sont montrés, et partent avec elle vers le modèle de cet ordinateur, jamais vers un service sur internet. Rien n'en est écrit sur le disque. Les passages partis avec une question restent dans la conversation, en mémoire,
  jusqu'à ce que vous choisissiez Nouvelle conversation ou que votre session se termine, même une fois l'interrupteur éteint.
- **Une réponse lue à voix haute** : éteint au départ. La voix est une voix de cet ordinateur, et rien de la réponse n'en sort pour cela.
- **Votre voix** : Grassfield ne l'entend pas. Pendant que vous tenez la touche de José, l'outil de dictée que vous avez choisi écoute et écrit. Ce qu'elle sait faire
  seule, comme un minuteur, est fait quand vous relâchez la touche : la météo est alors demandée, par Internet, et un site que vous nommez s'ouvre dans votre navigateur. Toute autre phrase
  attend Retour et ne va nulle part avant.
  Où cet outil envoie ce qu'il entend est écrit dans ses propres règles. Quand le panneau de José se ferme avant que les mots n'y soient, ou que vous appuyez sur Échap pendant qu'ils s'écrivent, il est
  demandé à cet outil de les abandonner. Voxtype (ses versions récentes) et Hex savent le faire, Hex tant que vous tenez la touche ; un autre peut encore les écrire là où
  se trouve alors le clavier.
- **Notifications** : les 200 dernières, sept jours au plus, avec leur texte. Le texte des notifications venues de votre téléphone n'est
  jamais écrit : seulement l'app, le nom du téléphone et l'heure. Réglages > Notifications permet un jour, ou rien du tout.
- **Historique du presse-papiers** : éteint d'origine. Une fois activé, il reste en mémoire, sauf si vous choisissez de le garder sur le
  disque. Ce que vous épinglez est toujours sur le disque, jusqu'à ce que vous l'enleviez. Les copies qu'un gestionnaire de mots de passe
  marque comme secrètes ne sont jamais enregistrées.
- **Mémos** : leur texte, jusqu'à ce que vous les supprimiez.
- **Mots de passe** : l'app montre et modifie ceux que votre navigateur Sanaga et vos emplacements réseau gardent dans le Coffre, que chiffre le mot de passe
  de votre session, sauf si le trousseau de votre ordinateur n'en a pas, comme Omarchy l'installe : le Coffre n'est alors pas chiffré. Elle n'en garde aucune copie et n'envoie rien : elle ne demande à personne si l'un d'eux a fuité. Un fichier que vous exportez contient vos mots
  de passe en clair, jusqu'à ce que vous le supprimiez ; celui que vous importez aussi, avec les clés de vos codes à usage unique s'il en a, et l'app propose de le
  mettre à la corbeille. Les clés de vos codes à usage unique sont dans le Coffre aussi : l'app ne les envoie nulle part et ne les écrit dans aucun fichier, ni celui que
  vous exportez, ni celui de vos appareils. Comme vos mots de passe, elles sont dans les sauvegardes que vous faites, à l'intérieur du Coffre, tel qu'il est : chiffré ou non. Ce qui a servi à en ajouter un contient encore sa clé : une image que vous choisissez est lue ici, et l'app propose de la mettre
  à la corbeille une fois le code ajouté ; une image que vous collez reste dans le presse-papiers, et dans son historique s'il est activé, jusqu'à ce que vous l'y supprimiez.
  Si vous activez « Entre vos appareils » (éteint d'origine), un fichier KeePass, dans le dossier que vous choisissez, contient aussi les mots de passe de vos sites,
  chiffrés avec un mot de passe que vous choisissez. Grassfield ne l'envoie nulle part : c'est le programme qui transporte ce dossier qui le fait, et qui obtient le
  fichier ne l'ouvre qu'avec son mot de passe. Ce dernier reste dans le Coffre. L'app retient où sont le fichier et les copies laissées à côté, quand les
  choses ont changé et quelles entrées ont un mot de passe avec un « \ » ou une espace au début dans un Coffre sans mot de passe, qui change ceux-là, ou y ont un autre nom d'utilisateur que dans le fichier, sans nom d'utilisateur, site ni mot de passe, et garde le fichier chiffré tel qu'il était avant sa dernière modification. Désactivé, cela
  disparaît, et le fichier reste jusqu'à ce que vous le supprimiez.
- **Terminal** : les dossiers et les noms des onglets de ses fenêtres ouvertes, pour les rétablir ; une fenêtre que vous fermez ne laisse
  rien. Le texte des volets, seulement si vous activez « Rétablir aussi le texte » dans les réglages du Terminal (éteint d'origine).
- **Profils et groupes de travail** : ce que chaque profil change, et le nom du réseau Wi-Fi qui en lance un quand vous l'avez choisi ; le
  genre de travail que vous avez donné à une app. La caméra, le réseau et vos réunions ne lancent un profil que si vous l'avez réglé ainsi, et
  rien n'est écrit sur le moment où cela arrive.
- **Recherche** : les résultats que vous avez choisis, pour les proposer en premier. Réglages > Recherche les efface.
- **Sauvegardes** : les emplacements que vous avez choisis, les dossiers exclus, le résultat des dernières sauvegardes, les noms des
  fichiers qui n'ont pas pu être lus ou qui ne sont pas revenus (100 au plus), et où se trouve la fiche de récupération tant qu'elle est encore
  sur cet ordinateur. Les clés sont seulement dans le Coffre.
- **Agenda** : les comptes que vous avez ajoutés et, pour les calendriers que vous affichez, le titre de chaque événement, son lieu, ses heures,
  votre propre réponse et l'adresse de la réunion, d'il y a une semaine à dans deux mois. Ni sa description, ni les adresses des autres
  personnes. Les mots de passe et les adresses secrètes sont seulement dans le Coffre. Supprimer le compte les efface tous ; Réglages le dit si
  le Coffre reste fermé et en contient encore un.
- **Tâches** : leurs mots, leur jour, et quand vous les avez ajoutées ou cochées, jusqu'à ce que vous les supprimiez ; une tâche cochée part le lendemain.
- **Le point du jour** : quand il vous a été dit, si vous l'avez replié, et quels événements vous ont été rappelés, par un numéro et une heure, sans leur
  titre. Quand vous choisissez Résumer dans la recherche, le texte de votre journée va au modèle de cet ordinateur, par le chemin que dit le bouton ; il
  n'est pas gardé.
- **Clés d'accès** (éteint d'origine) : pour chacune, sa clé privée, le site, et l'identifiant et les noms que le site a donnés à votre compte.
  Elles sont seulement dans le Coffre, jamais dans un fichier de Grassfield, et ne quittent cet ordinateur que dans une sauvegarde que vous
  faites. Un site reçoit ce que votre navigateur demande : la moitié publique de la clé, puis une signature chaque fois que vous dites oui et
  prouvez que c'est vous. Il apprend aussi que Grassfield garde la clé, par un numéro qui est le même pour tout le monde.
- **Votre téléphone** (Grassfield Connect, éteint d'origine) : vos contacts, tant que les messages sont autorisés. Pour nommer vos appels,
  et trouver qui appeler quand vous tapez dans la recherche, ils sont aussi lus par Bluetooth si vous l'autorisez sur le téléphone ; ceux-là
  restent en mémoire et partent avec le téléphone. Un appel lancé d'ici est passé par votre téléphone ; qui vous appelez n'est noté nulle
  part ici. Connect ouvre des ports aux réseaux privés où vous êtes, et montre le nom de votre ordinateur aux appareils proches. Un appareil
  que vous jumelez reçoit le niveau de batterie de votre ordinateur et, sauf si vous le refusez, ce qui est en lecture ; puis, une fois que
  vous autorisez chacun, ce que vous copiez, le texte des notifications de cet ordinateur et, pour un autre ordinateur Grassfield, les noms
  de vos bureaux, apps et documents ouverts. « Continuer sur » demande au navigateur l'adresse de la page, à ce moment-là seulement, et
  l'envoie à l'appareil choisi ; elle n'est notée nulle part ici. Un navigateur qui répond trop tard la laisse dans le presse-papiers, comme
  ce que vous copiez. La page d'une fenêtre privée ne part pas quand le navigateur la dit privée : Chromium, Firefox et Sanaga le font,
  d'autres non.
- **Votre téléphone comme caméra ou comme scanner** : pendant que vous l'utilisez, et seulement alors, cet ordinateur montre une page au seul
  téléphone de votre réseau qui a son code, et reçoit ses images, chiffrées, sans passer par internet. Celles de la caméra vont à vos apps et
  ne sont écrites nulle part. Les documents que vous envoyez sont écrits dans Téléchargements, les photos sans le lieu, la date ni les autres
  mots que votre téléphone y ajoute. Cet ordinateur garde les certificats qu'il a faits pour ses douze dernières adresses, chacun
  valable un an. Tant que la page est là, toute personne du même réseau peut voir qu'elle y est, et lire le certificat de cette adresse : il contient cette
  adresse, et ne nomme ni vous ni cet ordinateur.
- **Rapport de diagnostic** : écrit seulement à votre demande, dans Téléchargements. Les noms, les adresses et les secrets en sont retirés
  autant qu'un programme peut les trouver : lisez-le avant de le partager.
- **Ce que vous avez fait pour la Recherche** : vos propres commandes, liens et remplacements de texte, avec les noms que vous leur avez
  donnés, jusqu'à ce que vous les supprimiez.
- **Petites copies des images à l'écran** : la session dessine les icônes des apps, les pochettes d'album et les aperçus de vos fichiers
  à partir de petites copies qu'elle fabrique elle-même (256 pixels au plus), pour qu'aucune app ne puisse lui faire lire un fichier de
  son choix. Elles sont dans votre dossier de cache (`~/.cache/grassfield`), 128 Mio au plus, et sont supprimées à chaque démarrage de
  la session.

## Vos choix

Chaque service se désactive dans Réglages, et chaque élément gardé s'efface là ou avec son fichier. Grassfield ne tient aucun fichier sur vous :
la seule trace qui peut rester chez le projet est une ligne dans les journaux de connexion du serveur des paquets. Écrivez à
contact@grassfield.site pour toute question à ce sujet, ou pour faire effacer un message que vous nous avez envoyé.

Quand cette page change, sa date change, et la modification figure dans l'historique public du projet.
