# Le plan de la synchronisation

**Proposé le 31 décembre 2026, pas encore accepté.** Retrouver ses réglages, ses mots de passe et ses documents sur un autre ordinateur, dans l'espace en ligne que la
personne a déjà. Rien n'est construit. Ce document dit ce que ce sera, dans quel ordre, et ce que le propriétaire doit décider (§ 8). Le code vient après la 1.0 (Q-163),
sauf avis contraire du propriétaire ; les étapes 1 à 3 n'en demandent pas dans le produit.

## 1. Ce que le propriétaire a dit

Ces points prendront un numéro au cahier § 13 quand ce plan sera accepté.

- **Grassfield ne garde rien** : ni serveur, ni compte Grassfield, ni copie chez nous. L'idée d'un cloud à nous est mise de côté.
- **Chacun branche le service qu'il a déjà** : Google Drive, OneDrive et d'autres.
- **Les réglages sont chiffrés** avant de partir.
- **Les documents sont en clair**, donc lisibles sur le site du service et sur un téléphone.
- **Les mots de passe suivent aussi.** Ils restent dans le fichier KeePass, toujours chiffré (ADR-0120) : « en clair » ne vaut que pour les documents.

## 2. Ce que la personne voit

Une page **Synchronisation** dans Réglages. Tout est éteint au départ, et chaque partie s'allume seule.

1. **Elle choisit un service.** Son navigateur s'ouvre sur la page de Google ou de Microsoft. Grassfield ne voit jamais son mot de passe.
2. **Elle choisit ce qui part** : Réglages, Mots de passe, Documents. Pour les documents, la page dit : « Ces fichiers sont copiés tels quels. Google peut les lire. »
3. **Elle note son code de synchronisation**, qui ouvre les réglages et les mots de passe sur un autre ordinateur.
4. **Sur le nouvel ordinateur**, elle choisit le même service, tape le code, et prend ce qu'elle veut : les réglages de « moss », ses mots de passe, ses documents.

| Cas | Ce qui se passe |
|---|---|
| Hors ligne, batterie faible, connexion limitée | Rien ne part ; la page dit depuis quand. Même règle que Sauvegardes (BK7) |
| Espace du service plein | La page et une notification le disent. Rien n'est supprimé pour faire de la place |
| Accès retiré, ou expiré après des mois sans servir | « Se reconnecter » ; rien n'est perdu |
| Code perdu | Un ordinateur déjà branché le montre, après confirmation. Sans aucun ordinateur, réglages et mots de passe de l'espace sont perdus ; les documents restent |
| Arrêter | Les fichiers restent dans l'espace de la personne, l'accès est rendu au service, le Coffre l'oublie |

## 3. Ce qui part, et ce qui ne part jamais

Un dossier `Grassfield` dans l'espace de la personne :

| Partie | Forme | Sens |
|---|---|---|
| Réglages | un fichier chiffré **par ordinateur** | dans les deux sens |
| Mots de passe | le fichier KeePass de l'ADR-0120 | dans les deux sens |
| Documents | les fichiers, tels quels, dans un dossier par ordinateur | vers l'espace d'abord (étape 8), puis un dossier commun dans les deux sens (étape 9) |

**Réglages : une liste fermée**, écrite dans `config/schema/grassfield.schema.json`. Une clé nouvelle reste sur l'ordinateur tant que personne n'a dit le contraire.

| Suit la personne | Reste sur l'ordinateur |
|---|---|
| Apparence, densité, matière, accent, icônes, pointeur | Tout ce qui nomme un écran (`displays`, chaque `outputs`), l'énergie |
| Dock (apps épinglées, taille, place), barre de menus, fenêtres | Les chemins de dossiers et d'images : fond d'écran, dossiers du Dock, captures |
| Calme, profils (pas celui qui est en cours), notifications, région, horloge | **Le verrouillage** : rien reçu d'ailleurs ne l'affaiblit |
| Accessibilité, sons d'interface, raccourcis | **Les accords donnés** : José, services de Demander, confidentialité, mises à jour, sources du Store |

**Documents : ne partent jamais**, même dans un dossier choisi : la fiche de récupération de Sauvegardes, les fichiers cachés, les clés privées, un export de mots de
passe reconnu à ses colonnes. Un lien n'est pas suivi. Les fichiers trop gros sont laissés, comptés et nommés. La première fois, la personne voit combien de fichiers
partent, et lesquels sont laissés, avant l'envoi.

**Ne partent pas dans cette version** : les codes à usage unique (ADR-0125), les clés d'accès (R-6.21.3), les photos et vidéos en masse, l'historique du presse-papiers.

**Ce n'est pas une sauvegarde** : un fichier abîmé ici le devient là-bas. Sauvegardes reste à côté, chiffré, avec ses versions. La page le dit et y mène.

## 4. Comment c'est fait

- **Un seul programme parle au réseau** : `grassfield-cloud`, bâti comme `grassfield-backup` (un verbe, une réponse JSON). Réglages, le shell et Mots de passe n'ont pas de code
  réseau. Une minuterie et la surveillance des dossiers le lancent, et il se termine seul : rien ne tourne au repos (P1).
- **Le transport est `rclone`**, déjà facultatif pour Sauvegardes (ADR-0104). **La synchronisation est la nôtre** : la documentation de rclone réserve sa commande à deux sens
  (`bisync`) à un usage avancé, avec un risque de perte de données. L'essai de l'étape 3 peut faire préférer un accès direct aux services.
- **L'accès est le plus petit qui existe** : `drive.file` chez Google (les seuls fichiers que Grassfield a créés), le dossier de l'app chez Microsoft. Il est dans le Coffre, jamais
  dans un fichier, un argument ou un journal.
- **Réglages sans conflit** : chaque ordinateur n'écrit que son fichier et lit ceux des autres. La fusion se fait clé par clé, avec un compteur et non l'heure. Ce qui arrive passe par la
  porte du shell (`settings apply`, ADR-0020), donc par ses règles. Le dernier état se remet en un bouton.
- **Mots de passe** : `grassfield-cloud` transporte le fichier, comme Nextcloud ou Syncthing aujourd'hui. Si deux ordinateurs l'ont changé, il laisse une copie à côté, que l'app sait
  déjà fusionner (`docs/specs/passwords.md`). Il ne peut pas l'ouvrir.
- **Un seul code** pour les réglages et pour un fichier KeePass créé ici, fait par le générateur de l'ADR-0120 (vingt caractères). Un fichier qui existait garde son mot de passe.
  `grassfield-cloud` reçoit seulement une clé tirée du code, qui ouvre les réglages et rien d'autre ; le code n'est demandé qu'au moment de brancher un ordinateur.
- **Documents dans les deux sens** : les deux versions d'un conflit sont gardées (ADR-0093). Une suppression va à la corbeille du service, ou à celle de l'ordinateur ; plus de cinq à la fois se
  demandent. Un document reçu est traité comme un téléchargement, jamais lancé.

**Si l'espace en ligne est volé** : les documents se lisent, et la page l'a dit. Les réglages et les mots de passe restent fermés. Un fichier de réglages modifié
est refusé partout ; un fichier ancien remis à sa place l'est par tout ordinateur qui a vu plus récent, mais pas par un ordinateur neuf. La liste fermée ne contient rien qui lance un programme tout seul.

## 5. Les services

| Service | Accès limité à notre dossier | Ce que cela impose |
|---|---|---|
| Un dossier, WebDAV (Nextcloud) | oui, par le dossier choisi | Rien à enregistrer : c'est là que tout s'essaie en premier |
| Google Drive | oui, `drive.file` | **Un fichier posé dans le dossier depuis le téléphone ou le site ne se voit pas ici.** Le voir demanderait l'accès à tout le Drive, avec un audit de sécurité |
| OneDrive | oui, comptes personnels seulement | Un compte professionnel demanderait un accès plus large : pas dans cette version |
| Dropbox | oui | Leur accord est nécessaire peu après 50 personnes : ensuite, si on le demande |
| iCloud, Proton Drive | à étudier | Pas dans cette version |

**Trois contraintes de Google décident de la forme :**

1. **L'identifiant ne change jamais.** Les fichiers appartiennent à l'identifiant qui les a créés : en changer les cache tous à Grassfield. Le compte Google qui le porte doit donc durer.
2. **Le quota est commun à tous nos utilisateurs** : un million d'unités par minute dans l'offre gratuite, une liste de dossier en coûtant cent. Une passe qui relit cent dossiers toutes
   les quinze minutes plafonne à 1 500 ordinateurs ; une passe à trois cents unités, qui demande seulement ce qui a changé, à 50 000 (un calcul, à mesurer à l'étape 3). On n'envoie donc que
   ce qui change, et on ne relit jamais tout.
3. **L'offre gratuite ne facture jamais.** L'offre payante de Google, facturée à partir du 1er avril 2027, ne s'active pas toute seule : on ne l'active pas.

## 6. L'ordre

« Qui » : **A** un agent, **P** le propriétaire. Une pull request par étape. Une étape qui rate sa relecture de sécurité est laissée de côté (Q-82).

| # | Étape | Qui | Finie quand |
|---|---|---|---|
| | **Préparer, sans code dans le produit** | | |
| 1 | **Les décisions** : § 8, puis le cahier (un § 6.22, R-6.20.7 ajustée, § 13) et l'ADR | P, puis A | le propriétaire a accepté l'ADR |
| 2 | **Grassfield enregistré** chez Google et Microsoft : § 7 | P, textes par A | une connexion d'essai affiche le nom et le logo de Grassfield, sans avertissement |
| 3 | **Un essai jetable**, dans `spikes/` : les droits réduits avec rclone, l'accès renouvelé sans fichier, le coût d'une passe en unités, un KeePass enregistré depuis Android et iPhone | A, puis P | chaque point du § 9 a sa réponse écrite, et le transport est choisi |
| | **Construire, après la 1.0** | | |
| 4 | **Le socle** : `grassfield-cloud`, la page Synchronisation, se connecter, se déconnecter. Dossier et WebDAV d'abord | A | éteint, il n'y a ni processus, ni unité, ni requête (un essai comme `tests/ci/passwords_sync_off.py`) ; relecture R12 |
| 5 | **Sauvegardes vers Google Drive et OneDrive en un bouton**, prévu par l'ADR-0104 | A | une sauvegarde et une restauration réelles sur chaque service |
| 6 | **Les réglages** | A | deux et trois ordinateurs simulés finissent pareils, quel que soit l'ordre ; aucune clé hors de la liste ne passe ; relecture R12 |
| 7 | **Les mots de passe** | A | les essais de l'ADR-0120 passent à travers un service ; relecture R12, et un audit par une personne extérieure |
| 8 | **Les documents, vers l'espace** ; les reprendre sur un nouvel ordinateur | A | rien de la liste interdite ne part ; une coupure au milieu ne perd rien |
| 9 | **Les documents dans les deux sens**, dans un dossier commun | A | conflits, suppressions, noms refusés par un service et horloges fausses ont chacun leur essai ; aucune perte |
| 10 | **La suite, selon l'usage** : Dropbox, le code passé par Connect au lieu d'être tapé, les codes à usage unique | P | le propriétaire a choisi |

Les étapes 4 à 7 donnent déjà l'essentiel : un nouvel ordinateur retrouve son bureau et ses mots de passe. L'étape 9 est la plus risquée : elle peut attendre ou ne pas se faire.

Chaque étape met à jour sa spécification (`docs/specs/`), `PRIVACY.md` et `PRIVACY.fr.md`, et suit la définition de « terminé » de `CLAUDE.md`.

## 7. Ce que le propriétaire enregistre (étape 2)

Le détail des champs est dans l'ADR-0104, § 8.

- **Sur grassfield.site** : une page qui décrit Grassfield et mène à la politique de confidentialité et aux conditions d'utilisation, sans connexion demandée.
- **Google** : un projet « Grassfield », l'API Drive, le seul droit `drive.file`, un client « Desktop app », l'état « In production » (en « Testing », l'accès tombe après sept
  jours). Le domaine se prouve dans la Search Console avec le même compte. Google annonce deux à trois jours ouvrés pour vérifier le nom et le logo.
- **Microsoft** : une application publique, sans secret, avec `Files.ReadWrite.AppFolder` et `offline_access`, et l'adresse de retour `http://localhost`.

**Le coût** : aucun stockage à payer. Restent l'entretien, le support, et le temps de suivre les règles des deux sociétés.

## 8. À décider

| Question | Proposition |
|---|---|
| Avant ou après la 1.0 ? | **Après.** Les étapes 1 à 3 peuvent commencer maintenant, sans retarder la 1.0 |
| Quels services au départ ? | **Dossier, WebDAV, Google Drive et OneDrive personnel** |
| Quels documents par défaut ? | **Aucun** tant que la personne n'a pas choisi ; le dossier Documents est proposé en premier |
| Un code ou deux ? | **Un seul** pour les réglages et les mots de passe |
| À quel compte Google et Microsoft rattacher Grassfield ? | **Un compte réservé à Grassfield**, avec un second accès de secours : le perdre couperait tout le monde |

## 9. Ce qui n'est pas vérifié

- rclone avec le seul dossier de l'app chez Microsoft : ses droits se règlent, mais sa documentation ne parle pas de ce dossier.
- Le renouvellement de l'accès sans que rclone écrive de fichier.
- Ce que font KeePassDX, KeePassium et Strongbox en enregistrant : une app qui recrée le fichier au lieu de le modifier le cacherait à Grassfield chez Google.
- Les limites de Microsoft pour une app de comptes personnels.
- Les pages de Google, de Microsoft et de Dropbox ont été lues en extraits de recherche, le 31 décembre 2026 ; celles de rclone, dans ses sources (1.76.1). À relire à l'étape 2.

Sources : [droits de Drive](https://developers.google.com/workspace/drive/api/guides/api-specific-auth) ·
[quotas de Drive](https://developers.google.com/workspace/drive/api/guides/quotas) ·
[offres et facturation](https://developers.google.com/workspace/guides/quota-pricing) ·
[vérification du nom](https://developers.google.com/identity/protocols/oauth2/production-readiness/brand-verification) ·
[durée de l'accès Google](https://developers.google.com/identity/protocols/oauth2) ·
[droits de Microsoft Graph](https://learn.microsoft.com/en-us/graph/permissions-reference) ·
[durée de l'accès Microsoft](https://learn.microsoft.com/en-us/entra/identity-platform/refresh-tokens) ·
[Dropbox](https://www.dropbox.com/developers/reference/developer-guide) ·
[rclone et Drive](https://rclone.org/drive/) · [rclone bisync](https://rclone.org/bisync/)
