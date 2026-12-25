# Install Grassfield / Installer Grassfield

PUBLISHED, BETA ONLY (ADR-0043 h, owner decisions of 2026-11-04 and 2026-11-05). The repository is at
https://packages.grassfield.site with signing key E4921A382C349308BAA50D2F44C31B5D862EBEFA. Since 2026-11-05 the official
site's Download page gives this installation (commands, requirements, the key's fingerprint and the script's checksum, an
independent copy of the host's .sha256); the site stays noindex and the legal review stays mandatory before any public
announcement. The only channel is beta (its latest release candidate; the script installs from it by default and refuses `--channel stable`
while stable is empty). The checksum below is for the script rendered from the current `repository.conf` and `VERSION`
(`just render-install`; recompute it with `sha256sum` after any change to the template, the conf or VERSION, and update the
site's copy with it). Publié en bêta : la page Télécharger du site donne l'installation depuis le 2026-11-05 ; le site reste
noindex et la revue juridique précède toute annonce.

---

## English

Grassfield is a desktop session for **Omarchy 4.6 or newer**, or an Omarchy development build (`omarchy-dev`) 4.0.0.r7608 or newer (Arch Linux, x86_64). Installing it does not remove Omarchy: you
choose which one starts at login, and you can go back at any time.

### Before you start
- A working Omarchy 4.6 or newer (its login manager, greetd, runs Grassfield's login screen; from 4.0.6 on, the script offers Omarchy's own update first; or `omarchy-dev` 4.0.0.r7608+, the oldest development build Grassfield was tested on) with about 4 GiB free, and `pacman-contrib`. If updates are waiting, the script says how many and asks "Install them now? [Y/n]" (`--yes` answers yes): it then runs Omarchy's own update and goes on; answer no and it stops, changing nothing.
- An administrator account (the script asks for your password with `sudo`, once, at the start).
- Omarchy's snapshots are used if they are set up: the script takes one before it changes anything. Without a snapshot
  configuration it goes on and says so, as Omarchy's own update does; if a snapshot fails, it asks whether to go on without one.

### Install
Open a terminal in Omarchy. Do not use `sudo` yourself. One line:
```bash
curl -fsSL https://packages.grassfield.site/install/grassfield-install.sh | bash
```
Or, to look at the script and check it first (download, check, run):
```bash
curl -fsSLO https://packages.grassfield.site/install/grassfield-install.sh
curl -fsSLO https://packages.grassfield.site/install/grassfield-install.sh.sha256
sha256sum -c grassfield-install.sh.sha256 && bash grassfield-install.sh
```
Checksum: `SHA256: 10acb261337034941e2aeb7882b17a149e9b131bb79620ebae5714d015d89cde` (`grassfield-install.sh`), also published next to the script as `grassfield-install.sh.sha256`; the site and the README will carry it at the announcement (SITE.PLACEHOLDER, README.PLACEHOLDER).

**What each form protects against, and what it does not**
- *The one line* runs whatever the host serves at that moment. You rely on the TLS connection to the host and on the host
  itself. You cannot read the script first, but it still shows you a plan and asks you to confirm before it changes anything.
- *Download, check, run* lets you read the script and run it only if the checksum matches. A checksum downloaded **from the same
  host proves nothing against a compromised host**: whoever controls the host can serve a script and a matching checksum. It
  protects against a damaged or cut download. To get a real check, compare the checksum with the copy published at the other
  places above (the site and the README), which an attacker would also have to change.
- In both cases the signing key is pinned inside the script (fingerprint `E4921A382C349308BAA50D2F44C31B5D862EBEFA`, to compare with the site).
  The script fetches the key into a temporary keyring and checks that its **primary** key has exactly that fingerprint before
  pacman sees it. Packages are then accepted only if their signature verifies against a key pacman trusts.
- **The Grassfield key becomes trusted by pacman for every repository, not only Grassfield's** (pacman does not limit a key
  to one repository). Whoever holds that key could sign a package for any repository. This is the cost of installing from a
  third-party repository; `--uninstall` removes the key.

### What happens
1. The script checks your system first and prints what is wrong with the exact fix, without changing anything.
2. It shows a **plan** in a few lines (what changes, what does not, how long, how to go back) and asks you to confirm: this is the
   only question, with your password; the computer then stays awake until the end. `d` shows every step and command, which the log
   keeps too. `--dry-run` shows all of it and stops; `--yes` skips the question; `--channel beta` follows the beta channel; `--session omarchy` keeps Omarchy as your next login;
   `--without-login-themes` skips the login and boot screens; `--help` lists the options.
3. It changes, in this order: a snapshot; trusts the signing key in pacman; adds the `[grassfield]` repository
   (`/etc/pacman.d/grassfield.conf` and two lines at the end of `/etc/pacman.conf`; a dated copy of `pacman.conf` is kept next
   to it); installs `grassfield-desktop`, `grassfield-compositor`, `grassfield-store` and `grassfield-login-themes` (and the data to
   read text in a picture in your language, `tesseract-data-…`, unless it is English, which Omarchy has); hands the
   repository to `grassfield-channel-set`; makes Grassfield the session of your next login; activates the Grassfield login
   screen and boot screen (the boot image is rebuilt the way Omarchy does it, which takes a minute). The snapshot does **not**
   cover `/boot` (the boot partition is outside it), so it cannot undo a boot image. If the rebuild fails, the script sets the
   previous boot theme back and runs Omarchy's rebuild again; if that fails too it stops and tells you the exact command to
   retry. In that case the computer may start the previous entry, and you can pick a snapshot entry in Limine's menu at start.
   A boot problem found later is handled with Esc at the disk prompt, Limine's menu, or `--uninstall`.
4. **If anything fails between adding the repository and installing the packages, the script puts everything back** (the
   repository lines, its file, the key, the downloaded package lists) and tells you how to retry.
5. Everything is logged to `~/.local/state/grassfield/install.log`.

It never reorders your repositories and never touches Omarchy's files.

### After the install
Restart the computer once. The first start shows the new boot screen: type the disk password as usual (Esc shows the plain text
prompt). Updates then arrive in Settings > General > Updates. The login screen is Grassfield's own, on greetd (Omarchy 4.6
and later): type your password and Grassfield starts; with several accounts on the computer, choose yours first (arrows, then
Return). If Omarchy signs you in by itself at boot (autologin), that starts Grassfield too. Omarchy's greetd configuration
(`/etc/greetd/config.toml`) is never edited: Grassfield reads it at each start of the login screen and keeps its user and
autologin. If Grassfield's login screen ever fails to come up, the next start shows Omarchy's for the rest of that boot.

Grassfield no longer supports SDDM, the login manager of Omarchy before 4.6 (owner decision Q-30, ADR-0071 A-13). On such a
machine the install script offers Omarchy's own update first (it moves the login screen to greetd) and stops, changing
nothing of Grassfield, if the login manager is still not greetd afterwards: restart, then run it again.

`grassfield-login-check` says whether the login screen reaches Grassfield.

### Go back to Omarchy
- From the next login on: Settings > General > At the Next Login, choose Omarchy, then log out (in a terminal: `grassfield-login set
  omarchy`). To come back: "Grassfield at the Next Login" in Omarchy's launcher, or `grassfield-login set grassfield`, then log out.
- A session that ends within 20 s of its start twice in a row makes the next login start the other session once
  (grassfield-login, SS-11).
- Remove Grassfield completely: run the script again with `--uninstall` (`bash grassfield-install.sh --uninstall`). It takes a
  snapshot, turns Grassfield updates off, switches the session back to Omarchy, puts the previous login and boot screens back,
  removes the packages, the `[grassfield]` repository and the key, deletes the files that only matter inside Grassfield (portal
  link, pointer theme, cache). Your Grassfield
  settings and state (including the session's default-app list) are kept: the script prints where they are and the one command
  that deletes them. The system group `grassfield-update` is kept, as Arch does for system groups. Restart once. On greetd,
  removing `grassfield-desktop` removes Grassfield's login screen: from that restart greetd shows Omarchy's, exactly as before.
- Keep Grassfield installed but use Omarchy's own login screen (greetd): as root, link
  `/etc/systemd/system/greetd.service.d/zz-grassfield.conf` to `/dev/null`, then restart.

Run the install again at any time to repair or update: it never duplicates anything.

### Omarchy 4.6: check the login screen (owner, real machine)
What only a real Omarchy 4.6 machine shows (ADR-0071; nothing here restarts greetd from inside a session):
1. After the install, restart. The login screen is Grassfield's (its form, your name, the keyboard layout of
   `/etc/vconsole.conf`); `journalctl -b -t grassfield-greetd` says "the login screen is Grassfield's".
2. A wrong password: the message, the empty field, a second try. The right one: Grassfield starts;
   `loginctl show-session $XDG_SESSION_ID -p Service -p Desktop` shows `omarchy-login`; `journalctl -b -t grassfield-session`
   shows grassfield-login.
3. `grassfield-login set omarchy`, log out: the login screen starts Omarchy. `grassfield-login set grassfield` to come back.
4. With Omarchy's autologin on (`sudo omarchy-system-login YOUR_USER --autologin`), restart: Grassfield starts without the
   login screen; log out: the login screen.
5. `grassfield-login-check`: no WARN. `systemctl cat greetd` ends with Grassfield's drop-in, and `greetd --help` lists
   `--config`.
6. `--uninstall`, restart: Omarchy's own login screen; `/etc/greetd/config.toml` is the file Omarchy wrote.

---

## Français

Grassfield est une session de bureau pour **Omarchy 4.6 ou plus récent**, ou une version de développement d'Omarchy (`omarchy-dev`) 4.0.0.r7608 ou plus récente (Arch Linux, x86_64). L'installer ne supprime pas
Omarchy : vous choisissez ce qui démarre à la connexion et vous pouvez revenir en arrière à tout moment.

### Avant de commencer
- Un Omarchy 4.6 ou plus récent (son gestionnaire de connexion, greetd, fait tourner l'écran de connexion de Grassfield ; à partir de la 4.0.6, le script propose d'abord la mise à jour d'Omarchy ; ou `omarchy-dev` 4.0.0.r7608+, la plus ancienne version de développement testée avec Grassfield) qui fonctionne, avec environ 4 Gio libres, et `pacman-contrib`. Si des mises à jour attendent, le script dit combien et demande « Les installer maintenant ? [O/n] » (`--yes` répond oui) : il lance alors la mise à jour d'Omarchy puis continue ; répondez non et il s'arrête sans rien changer.
- Un compte administrateur (le script demande votre mot de passe via `sudo`, une seule fois, au début).
- Les instantanés d'Omarchy sont utilisés s'ils sont configurés : le script en prend un avant toute modification. Si rien n'est
  configuré, il continue en le disant, comme la mise à jour d'Omarchy ; si un instantané échoue, il demande s'il faut continuer sans.

### Installer
Ouvrez un terminal dans Omarchy. N'utilisez pas `sudo` vous-même. Une ligne :
```bash
curl -fsSL https://packages.grassfield.site/install/grassfield-install.sh | bash
```
Ou, pour lire et vérifier le script d'abord (télécharger, vérifier, lancer) :
```bash
curl -fsSLO https://packages.grassfield.site/install/grassfield-install.sh
curl -fsSLO https://packages.grassfield.site/install/grassfield-install.sh.sha256
sha256sum -c grassfield-install.sh.sha256 && bash grassfield-install.sh
```
Limite connue : la seule somme publiée aujourd'hui est servie par le même hôte que le script ; elle protège d'un téléchargement
abîmé, pas d'un hôte compromis. Une copie indépendante (site, README) viendra avec l'annonce.

Somme de contrôle : `SHA256: 10acb261337034941e2aeb7882b17a149e9b131bb79620ebae5714d015d89cde` (`grassfield-install.sh`), aussi publiée à côté du script (`grassfield-install.sh.sha256`) ; le site et le README la porteront à l'annonce (SITE.PLACEHOLDER, README.PLACEHOLDER).

**Ce que chaque forme protège, et ce qu'elle ne protège pas**
- *La ligne unique* exécute ce que l'hôte sert à cet instant. Vous vous appuyez sur la connexion TLS vers l'hôte et sur l'hôte
  lui-même. Vous ne pouvez pas lire le script avant, mais il affiche quand même un plan et demande confirmation avant de modifier quoi que ce soit.
- *Télécharger, vérifier, lancer* vous permet de lire le script et de ne le lancer que si la somme correspond. Une somme
  téléchargée **depuis le même hôte ne prouve rien contre un hôte compromis** : qui contrôle l'hôte peut servir un script et la
  somme qui lui correspond. Elle protège d'un téléchargement abîmé ou coupé. Pour une vraie vérification, comparez la somme avec
  la copie publiée ailleurs (le site et le README), qu'un attaquant devrait aussi modifier.
- Dans les deux cas la clé de signature est fixée dans le script (empreinte `E4921A382C349308BAA50D2F44C31B5D862EBEFA`, à comparer avec le
  site). Le script récupère la clé dans un trousseau temporaire et vérifie que sa clé **primaire** a exactement cette empreinte
  avant que pacman la voie. Les paquets ne sont ensuite acceptés que si leur signature est vérifiée par une clé de confiance de pacman.
- **La clé de Grassfield devient une clé de confiance de pacman pour tous les dépôts, pas seulement celui de Grassfield**
  (pacman ne limite pas une clé à un dépôt). Qui détient cette clé pourrait signer un paquet pour n'importe quel dépôt. C'est le
  prix d'une installation depuis un dépôt tiers ; `--uninstall` retire la clé.

### Ce qui se passe
1. Le script vérifie d'abord votre système et affiche ce qui ne va pas avec le correctif exact, sans rien modifier.
2. Il affiche un **plan** en quelques lignes (ce qui change, ce qui ne change pas, la durée, comment revenir en arrière) et vous
   demande de confirmer : c'est la seule question, avec votre mot de passe ; l'ordinateur reste ensuite éveillé jusqu'à la fin. `d`
   montre chaque étape et chaque commande, que le journal garde aussi. `--dry-run` montre tout cela et s'arrête ;
   `--yes` supprime la question ; `--channel beta` suit le canal bêta ; `--session omarchy` garde Omarchy à votre prochaine
   connexion ; `--without-login-themes` saute les écrans de connexion et de démarrage ; `--help` liste les options.
3. Il modifie, dans cet ordre : un instantané ; fait confiance à la clé de signature dans pacman ; ajoute le dépôt `[grassfield]`
   (`/etc/pacman.d/grassfield.conf` et deux lignes à la fin de `/etc/pacman.conf` ; une copie datée de `pacman.conf` est gardée à
   côté) ; installe `grassfield-desktop`, `grassfield-compositor`, `grassfield-store` et `grassfield-login-themes` (et de quoi lire
   dans votre langue le texte d'une image, `tesseract-data-…`, sauf en anglais, qu'Omarchy a déjà) ; confie le dépôt à
   `grassfield-channel-set` ; fait de Grassfield la session de votre prochaine connexion ; active l'écran de connexion et l'écran de
   démarrage Grassfield (l'image de démarrage est reconstruite comme le fait Omarchy, ce qui prend une minute). L'instantané ne
   couvre **pas** `/boot` (la partition de démarrage est hors de lui), il ne peut donc pas annuler une image de démarrage. Si la
   reconstruction échoue, le script remet l'ancien thème de démarrage et relance la reconstruction d'Omarchy ; si elle échoue
   aussi, il s'arrête et donne la commande exacte pour réessayer. Dans ce cas l'ordinateur peut démarrer l'entrée précédente, et
   vous pouvez choisir un instantané dans le menu de Limine au démarrage. Un problème de démarrage découvert plus tard se
   règle avec Échap à l'invite du disque, le menu de Limine, ou `--uninstall`.
4. **Si quelque chose échoue entre l'ajout du dépôt et l'installation des paquets, le script remet tout** (les lignes du
   dépôt, son fichier, la clé, les listes de paquets téléchargées) et vous explique comment réessayer.
5. Tout est écrit dans `~/.local/state/grassfield/install.log`.

Il ne réordonne jamais vos dépôts et ne touche jamais aux fichiers d'Omarchy.

### Après l'installation
Redémarrez l'ordinateur une fois. Le premier démarrage affiche le nouvel écran de démarrage : saisissez le mot de passe du disque comme
d'habitude (Échap affiche l'invite texte simple). Les mises à jour arrivent ensuite depuis Réglages > Général > Mises à jour. L'écran de
connexion est celui de Grassfield, avec greetd (Omarchy 4.6 et plus récent) : saisissez votre mot de passe et Grassfield démarre ;
s'il y a plusieurs comptes sur l'ordinateur, choisissez d'abord le vôtre (flèches, puis Entrée). Si Omarchy vous ouvre la session tout
seul au démarrage (connexion automatique), c'est aussi Grassfield qui démarre. La configuration greetd d'Omarchy
(`/etc/greetd/config.toml`) n'est jamais modifiée : Grassfield la lit à chaque démarrage de l'écran de connexion et en garde
l'utilisateur et la connexion automatique. Si l'écran de connexion de Grassfield ne s'affiche pas, le démarrage suivant montre
celui d'Omarchy jusqu'au prochain redémarrage.

Grassfield ne prend plus en charge SDDM, le gestionnaire de connexion d'Omarchy avant la 4.6 (décision Q-30, ADR-0071 A-13).
Sur un tel ordinateur, le script d'installation propose d'abord la mise à jour d'Omarchy (elle fait passer l'écran de connexion
à greetd) et s'arrête, sans rien installer de Grassfield, si le gestionnaire de connexion n'est toujours pas greetd ensuite :
redémarrez, puis relancez-le.

`grassfield-login-check` dit si l'écran de connexion mène bien à Grassfield.

### Revenir à Omarchy
- À partir de la prochaine connexion : Réglages > Général > À la prochaine connexion, choisissez Omarchy, puis fermez la session
  (dans un terminal : `grassfield-login set omarchy`). Pour revenir : « Grassfield à la prochaine connexion » dans le lanceur
  d'Omarchy, ou `grassfield-login set grassfield`, puis fermez la session.
- Une session qui se termine moins de 20 s après son début deux fois de suite fait démarrer l'autre session une fois à la
  connexion suivante (grassfield-login, SS-11).
- Retirer Grassfield complètement : relancez le script avec `--uninstall` (`bash grassfield-install.sh --uninstall`). Il prend un
  instantané, désactive les mises à jour Grassfield, remet la session sur Omarchy, remet les écrans de connexion et de démarrage
  précédents, retire les paquets, le dépôt `[grassfield]` et la clé, supprime les fichiers qui ne servent qu'à Grassfield
  (lien des portails, thème de pointeur, cache). Vos réglages et votre état Grassfield (dont la liste des applications par défaut de la session) sont gardés : le script
  indique où ils sont et la commande qui les supprime. Le groupe système `grassfield-update` est conservé, comme Arch le fait pour
  les groupes système. Redémarrez une fois. Avec greetd, retirer `grassfield-desktop` retire l'écran de connexion de Grassfield :
  dès ce redémarrage greetd affiche celui d'Omarchy, exactement comme avant.
- Garder Grassfield installé mais utiliser l'écran de connexion d'Omarchy (greetd) : en root, faites de
  `/etc/systemd/system/greetd.service.d/zz-grassfield.conf` un lien vers `/dev/null`, puis redémarrez.

Relancez l'installation à tout moment pour réparer ou mettre à jour : rien n'est jamais dupliqué.

### Omarchy 4.6 : vérifier l'écran de connexion (propriétaire, vraie machine)
Ce que seule une vraie machine Omarchy 4.6 montre (ADR-0071 ; rien ici ne redémarre greetd depuis une session) :
1. Après l'installation, redémarrez. L'écran de connexion est celui de Grassfield (sa forme, votre nom, la disposition de clavier
   de `/etc/vconsole.conf`) ; `journalctl -b -t grassfield-greetd` dit « the login screen is Grassfield's ».
2. Un mauvais mot de passe : le message, le champ vide, un nouvel essai. Le bon : Grassfield démarre ;
   `loginctl show-session $XDG_SESSION_ID -p Service -p Desktop` affiche `omarchy-login` ; `journalctl -b -t grassfield-session`
   montre grassfield-login.
3. `grassfield-login set omarchy`, fermez la session : l'écran de connexion démarre Omarchy. `grassfield-login set grassfield`
   pour revenir.
4. Avec la connexion automatique d'Omarchy (`sudo omarchy-system-login VOTRE_UTILISATEUR --autologin`), redémarrez : Grassfield
   démarre sans écran de connexion ; fermez la session : l'écran de connexion.
5. `grassfield-login-check` : aucun WARN. `systemctl cat greetd` se termine par le fichier de Grassfield, et `greetd --help`
   liste `--config`.
6. `--uninstall`, redémarrez : l'écran de connexion d'Omarchy ; `/etc/greetd/config.toml` est le fichier écrit par Omarchy.
