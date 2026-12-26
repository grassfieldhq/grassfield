# Install Grassfield / Installer Grassfield

[English](#english) · [Français](#français)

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
Checksum: `SHA256: 5d327ec763473de6f8a965f5faa370fff17927f6288580d860b75a7d50817114` (`grassfield-install.sh`), also published next to the script as `grassfield-install.sh.sha256` and on the Download page of the site.

**What each form protects against, and what it does not**
- *The one line* runs whatever the host serves at that moment. You rely on the TLS connection to the host and on the host
  itself. You cannot read the script first, but it still shows you a plan and asks you to confirm before it changes anything.
- *Download, check, run* lets you read the script and run it only if the checksum matches. A checksum downloaded **from the same
  host proves nothing against a compromised host**: whoever controls the host can serve a script and a matching checksum. It
  protects against a damaged or cut download. To get a real check, compare the checksum with the copy on the site and
  on this page, which an attacker would also have to change.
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
   `--without-login-themes` skips the boot screen (the login screen comes with Grassfield); `--help` lists the options.
3. It changes, in this order: a snapshot; trusts the signing key in pacman; adds the `[grassfield]` repository
   (`/etc/pacman.d/grassfield.conf` and two lines at the end of `/etc/pacman.conf`; a dated copy of `pacman.conf` is kept next
   to it); installs `grassfield-desktop`, `grassfield-compositor`, `grassfield-store` and `grassfield-login-themes` (and the data to
   read text in a picture in your language, `tesseract-data-…`, unless it is English, which Omarchy has); hands the
   repository to `grassfield-channel-set`; makes Grassfield the session of your next login; makes Grassfield's boot
   screen the current one (the boot image is rebuilt the way Omarchy does it, which takes a minute). The login screen changes with
   `grassfield-desktop` itself. The snapshot does **not**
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
prompt). Updates then arrive in Settings › General › Updates. The login screen is Grassfield's own, on greetd (Omarchy 4.6
and later): type your password and Grassfield starts; with several accounts on the computer, choose yours first (arrows, then
Return). If Omarchy signs you in by itself at boot (autologin), that starts Grassfield too. Omarchy's greetd configuration
(`/etc/greetd/config.toml`) is never edited: Grassfield reads it at each start of the login screen and keeps its user and
autologin. If Grassfield's login screen ever fails to come up, the next start shows Omarchy's for the rest of that boot.

Grassfield no longer supports SDDM, the login manager of Omarchy before 4.6 (owner decision Q-30, ADR-0071 A-13). On such a
machine the install script offers Omarchy's own update first (it moves the login screen to greetd) and stops, changing
nothing of Grassfield, if the login manager is still not greetd afterwards: restart, then run it again.

`grassfield-login-check` says whether the login screen reaches Grassfield.

### Go back to Omarchy
- From the next login on: Settings › General › At the Next Login, choose Omarchy, then log out (in a terminal: `grassfield-login set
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
- Keep Grassfield installed but use Omarchy's own login screen: the commands are below, "The login screen does not work".

Run the install again at any time to repair or update: it never duplicates anything.

### If something goes wrong
Most repairs are typed in a **text console**. Press **Ctrl+Alt+F3**, type your user name, then your password. When you are done, type
`exit`, and press **Ctrl+Alt+F1** to come back to the desktop. Never type these commands with
`sudo` unless they show it.

- **The screen stays locked.** Ten wrong passwords block the account for two minutes: wait, then try again. If the lock screen no longer
  answers, start it again from the text console:
  ```bash
  systemctl --user restart grassfield-security.service
  ```
  Come back to the desktop: the lock screen is there again and takes your password. Your windows stay open. If that does not help,
  `systemctl reboot` restarts the computer (what is not saved is lost).
- **The screen is black, or the menu bar and the Dock are gone.** They come back by themselves in a minute or two. If they do not,
  open a terminal with Super+Return, or a text console, and type:
  ```bash
  systemctl --user restart grassfield-shell.service
  ```
  Your windows stay open.
- **Grassfield does not start, or you want Omarchy at once.** In a text console:
  ```bash
  grassfield-login set omarchy
  systemctl reboot
  ```
  Omarchy starts at the next login. A Grassfield that ends at once twice in a row does this by itself, for one login.
- **The login screen does not work.** If Grassfield's cannot come up, Omarchy's takes its place by itself after a few seconds. If it shows
  but cannot be used, ask for Omarchy's login screen in a text console:
  ```bash
  sudo mkdir -p /etc/systemd/system/greetd.service.d
  sudo ln -sf /dev/null /etc/systemd/system/greetd.service.d/zz-grassfield.conf
  systemctl reboot
  ```
  To have Grassfield's again: `sudo rm /etc/systemd/system/greetd.service.d/zz-grassfield.conf`, then restart.
- **Windows have lost their title bars** (after an update of Hyprland). Grassfield's window extension must be built again: click the
  notice that says so, or choose Repair in Settings › Windows, or type `grassfield-compositor-rebuild` in a terminal. It takes a few
  minutes; then log out and back in if the bars are not there yet. Meanwhile Super+W closes a window and Super+M puts it away. In
  Settings › Windows, "Rebuild the window extension after Hyprland updates" does it by itself the next time.
- **An update made things worse.** Restart and pick a snapshot of before in the start menu (Limine), or remove Grassfield (above).

To report what happened: Settings › General › About › Create Diagnostic Report…, or `grassfield-report` in a terminal. It writes one
file, without your name nor your documents; read it, then add it to
[a report on the project's page](https://github.com/grassfieldhq/grassfield/issues/new/choose).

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
Somme de contrôle : `SHA256: 5d327ec763473de6f8a965f5faa370fff17927f6288580d860b75a7d50817114` (`grassfield-install.sh`), aussi publiée à côté du script (`grassfield-install.sh.sha256`) et sur la page Télécharger du site.

**Ce que chaque forme protège, et ce qu'elle ne protège pas**
- *La ligne unique* exécute ce que l'hôte sert à cet instant. Vous vous appuyez sur la connexion TLS vers l'hôte et sur l'hôte
  lui-même. Vous ne pouvez pas lire le script avant, mais il affiche quand même un plan et demande confirmation avant de modifier quoi que ce soit.
- *Télécharger, vérifier, lancer* vous permet de lire le script et de ne le lancer que si la somme correspond. Une somme
  téléchargée **depuis le même hôte ne prouve rien contre un hôte compromis** : qui contrôle l'hôte peut servir un script et la
  somme qui lui correspond. Elle protège d'un téléchargement abîmé ou coupé. Pour une vraie vérification, comparez la somme avec
  la copie du site et celle de cette page, qu'un attaquant devrait aussi modifier.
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
   connexion ; `--without-login-themes` saute l’écran de démarrage (l’écran de connexion vient avec Grassfield) ; `--help` liste les options.
3. Il modifie, dans cet ordre : un instantané ; fait confiance à la clé de signature dans pacman ; ajoute le dépôt `[grassfield]`
   (`/etc/pacman.d/grassfield.conf` et deux lignes à la fin de `/etc/pacman.conf` ; une copie datée de `pacman.conf` est gardée à
   côté) ; installe `grassfield-desktop`, `grassfield-compositor`, `grassfield-store` et `grassfield-login-themes` (et de quoi lire
   dans votre langue le texte d'une image, `tesseract-data-…`, sauf en anglais, qu'Omarchy a déjà) ; confie le dépôt à
   `grassfield-channel-set` ; fait de Grassfield la session de votre prochaine connexion ; met en place l'écran de démarrage de
   Grassfield (l'image de démarrage est reconstruite comme le fait Omarchy, ce qui prend une minute). L'écran de connexion change
   avec `grassfield-desktop` lui-même. L'instantané ne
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
d'habitude (Échap affiche l'invite texte simple). Les mises à jour arrivent ensuite depuis Réglages › Général › Mises à jour. L'écran de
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
- À partir de la prochaine connexion : Réglages › Général › À la prochaine connexion, choisissez Omarchy, puis fermez la session
  (dans un terminal : `grassfield-login set omarchy`). Pour revenir : « Grassfield à la prochaine connexion » dans le lanceur
  d'Omarchy, ou `grassfield-login set grassfield`, puis fermez la session.
- Une session qui se termine moins de 20 s après son début deux fois de suite fait démarrer l'autre session une fois à la
  connexion suivante (grassfield-login, SS-11).
- Retirer Grassfield complètement : relancez le script avec `--uninstall` (`bash grassfield-install.sh --uninstall`). Il prend un
  instantané, désactive les mises à jour Grassfield, remet la session sur Omarchy, remet les écrans de connexion et de démarrage
  précédents, retire les paquets, le dépôt `[grassfield]` et la clé, supprime les fichiers qui ne servent qu'à Grassfield
  (lien des portails, thème de pointeur, cache). Vos réglages et votre état Grassfield (dont la liste des apps par défaut de la session) sont gardés : le script
  indique où ils sont et la commande qui les supprime. Le groupe système `grassfield-update` est conservé, comme Arch le fait pour
  les groupes système. Redémarrez une fois. Avec greetd, retirer `grassfield-desktop` retire l'écran de connexion de Grassfield :
  dès ce redémarrage greetd affiche celui d'Omarchy, exactement comme avant.
- Garder Grassfield installé mais utiliser l'écran de connexion d'Omarchy : les commandes sont plus bas, « L'écran de connexion ne
  marche pas ».

Relancez l'installation à tout moment pour réparer ou mettre à jour : rien n'est jamais dupliqué.

### Si quelque chose ne va pas
La plupart des réparations se tapent dans une **console de texte**. Appuyez sur **Ctrl+Alt+F3**, tapez votre nom d'utilisateur, puis
votre mot de passe. Quand vous avez fini, tapez `exit`, puis appuyez sur **Ctrl+Alt+F1** pour revenir au bureau. N'ajoutez jamais `sudo` à ces commandes si elles ne le montrent pas.

- **L'écran reste verrouillé.** Dix mots de passe faux bloquent le compte pendant deux minutes : attendez, puis réessayez. Si l'écran
  verrouillé ne répond plus, relancez-le depuis la console de texte :
  ```bash
  systemctl --user restart grassfield-security.service
  ```
  Revenez au bureau : l'écran verrouillé est de nouveau là et prend votre mot de passe. Vos fenêtres restent ouvertes. Si cela ne suffit
  pas, `systemctl reboot` redémarre l'ordinateur (ce qui n'est pas enregistré est perdu).
- **L'écran est noir, ou la barre des menus et le Dock ont disparu.** Ils reviennent tout seuls en une minute ou deux. Sinon, ouvrez un
  terminal avec Super+Entrée, ou une console de texte, et tapez :
  ```bash
  systemctl --user restart grassfield-shell.service
  ```
  Vos fenêtres restent ouvertes.
- **Grassfield ne démarre pas, ou vous voulez Omarchy tout de suite.** Dans une console de texte :
  ```bash
  grassfield-login set omarchy
  systemctl reboot
  ```
  Omarchy démarre à la prochaine connexion. Un Grassfield qui s'arrête aussitôt deux fois de suite le fait tout seul, pour une connexion.
- **L'écran de connexion ne marche pas.** Si celui de Grassfield ne peut pas s'afficher, celui d'Omarchy prend sa place tout seul après
  quelques secondes. S'il s'affiche mais ne sert à rien, demandez celui d'Omarchy dans une console de texte :
  ```bash
  sudo mkdir -p /etc/systemd/system/greetd.service.d
  sudo ln -sf /dev/null /etc/systemd/system/greetd.service.d/zz-grassfield.conf
  systemctl reboot
  ```
  Pour retrouver celui de Grassfield : `sudo rm /etc/systemd/system/greetd.service.d/zz-grassfield.conf`, puis redémarrez.
- **Les fenêtres n'ont plus de barre de titre** (après une mise à jour d'Hyprland). Il faut reconstruire l'extension des fenêtres de
  Grassfield : cliquez sur la notification qui le propose, ou choisissez Réparer dans Réglages › Fenêtres, ou tapez
  `grassfield-compositor-rebuild` dans un terminal. Cela prend quelques minutes ; fermez ensuite la session et rouvrez-la si les barres ne
  sont pas revenues. En attendant, Super+W ferme une fenêtre et Super+M la range. Dans Réglages › Fenêtres, « Reconstruire l'extension des
  fenêtres après les mises à jour d'Hyprland » le fait tout seul la prochaine fois.
- **Une mise à jour a tout abîmé.** Redémarrez et choisissez un instantané d'avant dans le menu de démarrage (Limine), ou retirez
  Grassfield (plus haut).

Pour signaler ce qui s'est passé : Réglages › Général › À propos › Créer un rapport de diagnostic…, ou `grassfield-report` dans un
terminal. Il écrit un seul fichier, sans votre nom ni vos documents ; lisez-le, puis ajoutez-le à
[un signalement sur la page du projet](https://github.com/grassfieldhq/grassfield/issues/new/choose).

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
