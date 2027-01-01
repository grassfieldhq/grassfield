.pragma library

// The one vocabulary and the one matcher of every search that finds a setting (cahier des charges § 6.6, R-8.4; usage audit of
// 2026-12-24, T3): the sidebar search of Grassfield Settings and the shell's Search list the same pages, under the same names,
// with the same words, and read a query the same way. Pure but for the translation calls (tests/unit/tst_searchindex.qml).
//
// Reading a query: case, accents, hyphens, apostrophes and spaces do not count ("wifi" is "Wi-Fi", "ecran" is "Écran"); the words
// come in any order; the small words of a sentence ("le", "the") are dropped; a word matches at the start of a word, never in its
// middle ("fich" is not in "Afficher"). Only when nothing at all matches so, one typo is forgiven in words of four letters or more.

const EXACT = 100;
const PREFIX = 80;
const WORD = 65;
// The query's words, but not together ("night" and "light" in "night mode light mode"): just under the same words in a row.
const SCATTERED = 63;
// A keyword counts a little under the title.
const KEYWORD_FACTOR = 0.8;
// A match through a forgiven typo, under every real one (the shell's floor for a real match is 50).
const TYPO_FACTOR = 0.5;
const TYPO_MIN_LENGTH = 4;

const STOP_WORDS = new Set(["a", "an", "the", "of", "to", "on", "in", "my", "and", "or", "for", "le", "la", "les", "l", "un", "une", "des", "de", "du", "d",
    "et", "ou", "mon", "ma", "mes", "au", "aux", "en", "sur", "pour"]);

const COMBINING = /[\u0300-\u036f]/g;
// What separates words: spaces of every kind, ASCII and Latin-1 punctuation (not the letters ª µ º nor ² ³ ¼ ½ ¾), general
// punctuation, CJK marks. (The engine has no Unicode property escapes, so the ranges are written out.)
const SEPARATORS = /[\s!-\/:-@\[-`{-~\u00a0-\u00a9\u00ab-\u00b1\u00b4\u00b6-\u00b8\u00bb\u00bf\u2000-\u206f\u3000-\u303f]+/g;
const MAX_FOLDED = 4000;
let folded = new Map();

// The words of a text, folded and separated by single spaces.
function fold(s) {
    if (typeof s !== "string" || s === "")
        return "";
    const hit = folded.get(s);
    if (hit !== undefined)
        return hit;
    const f = folding(s);
    if (folded.size >= MAX_FOLDED)
        folded = new Map();
    folded.set(s, f);
    return f;
}

// The same without keeping it, for words that are not Grassfield's own (the menus of an application).
function folding(s) {
    return s.toLowerCase().normalize("NFD").replace(COMBINING, "").normalize("NFC").replace(/œ/g, "oe").replace(/æ/g, "ae").replace(/ß/g, "ss")
        .replace(SEPARATORS, " ").trim();
}

// Kept like the folded text it comes from (a list of its own per text, never changed by a caller): each letter typed asks for the words of
// every command and every page again.
let splitted = new Map();
function words(s) {
    const f = fold(s);
    if (f === "")
        return [];
    let list = splitted.get(f);
    if (list === undefined) {
        list = f.split(" ");
        if (splitted.size >= MAX_FOLDED)
            splitted = new Map();
        splitted.set(f, list);
    }
    return list;
}

// The words that carry a query's meaning: the small words go, unless there is nothing else.
function queryWords(query) {
    const all = words(query);
    const kept = all.filter(w => !STOP_WORDS.has(w));
    return kept.length > 0 ? kept : all;
}

// Whether `a` and `b` differ by one letter changed, added, left out, or two neighbours swapped.
function oneTypo(a, b) {
    if (a === b)
        return true;
    if (Math.abs(a.length - b.length) > 1)
        return false;
    let i = 0;
    while (i < a.length && i < b.length && a[i] === b[i])
        i++;
    if (a.length === b.length)
        return a.slice(i + 1) === b.slice(i + 1) || (a[i] === b[i + 1] && a[i + 1] === b[i] && a.slice(i + 2) === b.slice(i + 2));
    return a.length > b.length ? a.slice(i + 1) === b.slice(i) : a.slice(i) === b.slice(i + 1);
}

// Whether the word `q` typed with one slip starts (or is) the word `w`. The first letter counts: a slip on it is rare, and without
// it short words would find each other ("fire" and "wire").
function typoWord(w, q) {
    if (q.length < TYPO_MIN_LENGTH || w.length < TYPO_MIN_LENGTH - 1 || w[0] !== q[0])
        return false;
    return oneTypo(w, q) || (w.length > q.length && (oneTypo(w.slice(0, q.length), q) || oneTypo(w.slice(0, q.length + 1), q)))
        || (w.length >= q.length && oneTypo(w.slice(0, q.length - 1), q) && q.length > TYPO_MIN_LENGTH);
}

// How well one text answers the whole query: the same text (100), its beginning (80), the beginning of one of its words (65; the
// query's words in any order 63), else 0. `tight` is the query without its spaces.
function textScore(list, q, tight, typos) {
    if (list.length === 0 || q.length === 0)
        return 0;
    const whole = list.join("");
    // The query has lost its small words: the text is compared without its own ("mot de passe" is "mot passe").
    const bare = list.filter(w => !STOP_WORDS.has(w));
    if (whole === tight || bare.length === q.length && q.every(w => bare.indexOf(w) >= 0))
        return EXACT;
    if (whole.startsWith(tight))
        return PREFIX;
    // "wifi" in "réglages wi fi": the query without spaces starts at a word and may run over the next ones.
    let from = 0;
    for (const w of list) {
        if (whole.startsWith(tight, from))
            return WORD;
        from += w.length;
    }
    if (q.every(x => list.some(w => w.startsWith(x))))
        return q.length > 1 ? SCATTERED : WORD;
    if (typos && q.every(x => list.some(w => w.startsWith(x) || typoWord(w, x))))
        return WORD * TYPO_FACTOR;
    return 0;
}

// The score of an entry {title, keywords: [text]}: the title, a keyword a little under it, or every word of the query found
// somewhere in the two.
function score(entry, query, typos) {
    const q = queryWords(query);
    if (q.length === 0)
        return 0;
    const tight = q.join("");
    const title = words(entry.title);
    let best = textScore(title, q, tight, typos === true);
    const all = title.slice();
    for (const k of entry.keywords || []) {
        const list = words(k);
        best = Math.max(best, textScore(list, q, tight, typos === true) * KEYWORD_FACTOR);
        for (const w of list)
            all.push(w);
    }
    if (best === 0)
        best = textScore(all, q, tight, typos === true) * KEYWORD_FACTOR;
    return best;
}

// The entries that answer the query, best first (equal scores keep their order): [{entry, score, typo, at}]. A typo is forgiven only
// when nothing matches as typed.
function match(entries, query) {
    for (const typos of [false, true]) {
        const hits = [];
        for (let i = 0; i < entries.length; i++) {
            const s = score(entries[i], query, typos);
            if (s > 0)
                hits.push({entry: entries[i], score: s, typo: typos, at: i});
        }
        if (hits.length > 0)
            return hits.sort((a, b) => b.score - a.score || a.at - b.at);
    }
    return [];
}

// ---- What a query asks for ----------------------------------------------------------------------------------------------------

// The verbs of a command that switches something, folded, in English and French: with one of them the query asks for the action;
// without ("wifi") it names a thing, and a command that would cut that thing is never the answer Return gives.
const VERBS = new Set(["turn", "switch", "off", "disable", "stop", "cut", "enable", "toggle", "disconnect", "mute", "unmute",
    "couper", "coupe", "desactiver", "desactive", "eteindre", "eteins", "arreter", "arrete", "activer", "active", "allumer", "allume", "rallumer",
    "deconnecter", "deconnecte", "basculer", "remettre", "retablir"]);

function asksForAction(query) {
    return words(query).some(w => VERBS.has(w));
}

// ---- The pages of Grassfield Settings -------------------------------------------------------------------------------------------

// Every page, once: `group` (the sidebar's groups) or `parent` (the hub that opens a sub-pane), its name, its symbol, its translated
// keywords and `also`, the everyday words of both languages (someone who works in French types "wifi password" too), and `asks`, the
// phrases this page before any other is the answer to (typed whole they count more than a word found among another page's). One symbol,
// one meaning (UI audit of 2026-12-09, 5.10): only two panes about the same thing, of one name, share theirs (the two Keyboards). A function: a language change reads the names again.
function pages() {
    return [
        {id: "wifi", group: 1, title: qsTranslate("Main", "Wi-Fi"), icon: "wifi-3", keywords: qsTranslate("Main", "wireless network internet networkmanager"), also: "wifi wlan connexion sans fil réseau hidden network réseau masqué mot de passe wifi password"},
        {id: "bluetooth", group: 1, title: qsTranslate("Main", "Bluetooth"), icon: "bluetooth", keywords: qsTranslate("Main", "devices headphones pair connect"), also: "bt airpods earbuds écouteurs casque appairer jumeler manette controller"},
        // Grassfield Connect (cahier section 6.16, ADR-0103): the phones, tablets and other computers of the same person.
        {id: "connect", group: 1, title: qsTranslate("Main", "Connect"), icon: "phone", keywords: qsTranslate("Main", "connect phone tablet android iphone computer pair share files send notifications calls messages media kde connect"), also: "téléphone sms messages du téléphone smartphone android iphone kde connect whatsapp messenger appairer jumeler webcam caméra camera scanner numériser scan", asks: ["sms", "téléphone", "phone"]},
        {id: "network", group: 1, title: qsTranslate("Main", "Network"), icon: "network-wired", keywords: qsTranslate("Main", "ethernet wired ip address router dns firewall"), also: "internet câble cable lan filaire connexion proxy pare-feu"},
        {id: "vpn", group: 1, title: qsTranslate("Main", "VPN"), icon: "vpn", keywords: qsTranslate("Main", "vpn wireguard openvpn tunnel"), also: "réseau privé private network"},
        {id: "battery", group: 1, title: qsTranslate("Main", "Battery"), icon: "battery", keywords: qsTranslate("Main", "battery power low power mode energy health charging charge limit lid close sleep hibernation hibernate swap"), also: "autonomie veille capot fermer fermeture laptop économie d’énergie secteur power saving"},
        // Desktops: the power mode of Battery, without a battery (Battery and Energy are never both offered).
        {id: "energy", group: 1, title: qsTranslate("Main", "Energy"), icon: "bolt", keywords: qsTranslate("Main", "energy power mode low power high power performance sleep prevent automatic sleeping display off hibernation hibernate swap"), also: "économie d’énergie power saving veille consommation"},
        {id: "general", group: 2, title: qsTranslate("Main", "General"), icon: "gear", keywords: qsTranslate("Main", "about updates software update storage date time language region login items startup"), also: "omarchy session next login prochaine connexion revenir à omarchy"},
        {id: "accessibility", group: 2, title: qsTranslate("Main", "Accessibility"), icon: "person", keywords: qsTranslate("Main", "vision hearing physical motor zoom display motion alert flash keyboard"), also: "a11y handicap lisibilité malvoyant mal voir malentendant mal entendre tremblement trembler aide", asks: ["malvoyant"]},
        {id: "appearance", group: 2, title: qsTranslate("Main", "Appearance"), icon: "appearance", keywords: qsTranslate("Main", "dark light theme transparency material motion icons tint terminal"), also: "dark mode mode sombre light mode mode clair night mode mode nuit thème couleur d’accent accent color apparence look style"},
        {id: "desktop", group: 2, title: qsTranslate("Main", "Desktop & Dock"), icon: "desktop", keywords: qsTranslate("Main", "dock form horizon line mist shelf size position autohide hide indicators recent apps end task folders stacks desktop icons items screen corners"), also: "taskbar barre des tâches launcher lanceur bureaux workspaces"},
        // Split from Desktop & Dock (UI audit of 2026-12-09, 5.10): window behaviour, tiling and Plateaus have their own pane.
        {id: "windows", group: 2, title: qsTranslate("Main", "Windows"), icon: "overview", keywords: qsTranslate("Main", "window minimize animation fold shrink controls capsule left right titlebar title bar double-click tile tiling layouts layout editor zones suggestions margins plateaus window groups compositor extension rebuild"), also: "maximize agrandir snap côte à côte side by side réparer repair"},
        {id: "displays", group: 2, title: qsTranslate("Main", "Displays"), icon: "display", keywords: qsTranslate("Main", "monitor screen resolution refresh scale arrangement brightness contrast input source external display ddc"), also: "écran screens moniteurs second screen deuxième écran mirror recopie dupliquer duplicate projector projecteur hdmi luminosité night light veilleuse lumière bleue blue light éclairage nocturne warm colors hz"},
        {id: "menubar", group: 2, title: qsTranslate("Main", "Menu Bar"), icon: "control-center", keywords: qsTranslate("Main", "menu bar clock date time seconds 24-hour hide status items battery percentage sound calm focus now playing system stats processor memory agent usage limits world clock cities background transparent"), also: "barre du haut top bar horloge"},
        {id: "search", group: 2, title: qsTranslate("Main", "Search"), icon: "search", keywords: qsTranslate("Main", "search results history calculator conversions documents commands clipboard copy paste"), also: "chercher find presse-papiers"},
        // The system's AI, with her face (Q-195). "claude code" is the agents' page: the two words do not follow each other here.
        {id: "jose", group: 2, title: qsTranslate("Main", "José"), icon: "jose", keywords: qsTranslate("Main", "ask question model on this computer codex ollama claude"), also: "poser une question demander à un modèle ia intelligence artificielle ai assistant assistante chatgpt openai anthropic llm"},
        {id: "wallpaper", group: 2, title: qsTranslate("Main", "Wallpaper"), icon: "wallpaper", keywords: qsTranslate("Main", "background picture photo image folder slideshow shuffle colour color desktop picture"), also: "fond d’écran arrière-plan papier peint"},
        {id: "notifications", group: 3, title: qsTranslate("Main", "Notifications"), icon: "bell", keywords: qsTranslate("Main", "the feed calm do not disturb previews banners"), also: "alertes alerts messages"},
        {id: "sound", group: 3, title: qsTranslate("Main", "Sound"), icon: "volume-3", keywords: qsTranslate("Main", "volume output input speakers microphone mute audio alert sound effects beep feedback"), also: "haut-parleur micro casque headphones headset"},
        // One pane for the one mode (owner decision Q-42; docs/design-system.md section 13, « Calme »).
        {id: "calm", group: 3, title: qsTranslate("Main", "Calm"), icon: "moon", keywords: qsTranslate("Main", "calm quiet focus do not disturb silence banners schedule allowed apps"), also: "dnd silencieux silent"},
        // R-6.18.1, ADR-0115: several settings changed at once, and given back.
        {id: "profiles", group: 3, title: qsTranslate("Main", "Profiles"), icon: "profile", keywords: qsTranslate("Main", "profiles profile work development meeting personal mode automatic hours network camera"), also: "travail réunion personnel mode routine"},
        // The calendar accounts (cahier section 6.19, ADR-0113).
        {id: "agenda", group: 3, title: qsTranslate("Main", "Agenda"), icon: "calendar", keywords: qsTranslate("Main", "agenda calendar events meetings appointments accounts google outlook nextcloud caldav ics subscribe"), also: "calendrier calendriers événements rendez-vous réunions compte google outlook icloud fastmail webcal", asks: ["agenda", "calendrier", "calendar", "rendez-vous", "events"]},
        {id: "lock", group: 4, title: qsTranslate("Main", "Lock Screen"), icon: "lock", keywords: qsTranslate("Main", "idle inactivity password"), also: "verrouillage lock"},
        {id: "privacy", group: 4, title: qsTranslate("Main", "Privacy & Security"), icon: "hand", keywords: qsTranslate("Main", "privacy permissions location camera background screen sharing remote desktop apps flatpak portal security encryption disk password disk encryption luks"), also: "vie privée"},
        // ADR-0045 OC-6, OC-7: finger or security key for sudo and administrator prompts, finger for the lock screen.
        {id: "fingerprint", group: 4, title: qsTranslate("Main", "Fingerprint & Key"), icon: "fingerprint", keywords: qsTranslate("Main", "fingerprint reader enrol finger security key fido2 sudo administrator unlock password"), also: "yubikey biométrie biometrics"},
        // Q-59, ADR-0077: the accounts of the computer.
        {id: "users", group: 4, title: qsTranslate("Main", "Users"), icon: "people", keywords: qsTranslate("Main", "users accounts people person add new remove delete administrator admin standard password picture photo full name login"), also: "compte account famille family avatar"},
        {id: "keyboard", group: 5, title: qsTranslate("Main", "Keyboard"), icon: "keyboard", keywords: qsTranslate("Main", "shortcuts keys bindings modifier caps lock swap accents compose dictation voice typing speech model voxtype"), also: "layout disposition azerty qwerty bépo input source langue du clavier key repeat répétition"},
        {id: "mouse", group: 5, title: qsTranslate("Main", "Mouse"), icon: "mouse", keywords: qsTranslate("Main", "pointer tracking speed scrolling natural wheel bluetooth"), also: "souris cursor curseur gaucher gauchère left-handed main gauche double-clic double click clic boutons buttons bouton du milieu middle click paste coller", asks: ["gaucher", "gauchère", "left-handed", "double-clic", "double click", "bouton du milieu", "middle click"]},
        {id: "trackpad", group: 5, title: qsTranslate("Main", "Trackpad"), icon: "trackpad", keywords: qsTranslate("Main", "touchpad pointer tracking speed scrolling natural tap click secondary right click gestures swipe pinch"), also: "pavé tactile gaucher left-handed", asks: ["gaucher", "gauchère", "left-handed"]},
        {id: "printers", group: 5, title: qsTranslate("Main", "Printers"), icon: "printer", keywords: qsTranslate("Main", "printer printing print queue cups paper size default printer add remove airprint ipp everywhere"), also: "imprimante"},
        {id: "about", parent: "general", title: qsTranslate("Main", "About"), icon: "info", keywords: qsTranslate("Main", "version system hardware processor memory computer name graphics serial"), also: "à propos informations infos ram cpu gpu nom de l’ordinateur hostname"},
        {id: "software-update", parent: "general", title: qsTranslate("Main", "Updates"), icon: "arrow-down-circle", keywords: qsTranslate("Main", "software update upgrade new version release notes beta omarchy packages automatic"), also: "maj mise à jour"},
        {id: "storage", parent: "general", title: qsTranslate("Main", "Storage"), icon: "drive", keywords: qsTranslate("Main", "disk space volume free used documents downloads pictures music videos trash"), also: "espace disque ssd"},
        {id: "datetime", parent: "general", title: qsTranslate("Main", "Date & Time"), icon: "clock", keywords: qsTranslate("Main", "clock time zone city automatic network time ntp 24-hour"), also: "fuseau horaire timezone heure"},
        // Q-129, ADR-0104: the backups of the home folder.
        {id: "backups", parent: "general", title: qsTranslate("Main", "Backups"), icon: "drive-external", keywords: qsTranslate("Main", "backups backup restore copy save recovery external disk server cloud system snapshots rollback time previous versions lost deleted files history"), also: "sauvegarde sauvegarder mes documents copie de sécurité back up", asks: ["sauvegarde", "sauvegarder", "backup"]},
        {id: "login", parent: "general", title: qsTranslate("Main", "Login Items"), icon: "list", keywords: qsTranslate("Main", "login items startup autostart open at login background services"), also: "démarrage automatique lancer au démarrage boot"},
        {id: "language", parent: "general", title: qsTranslate("Main", "Language & Region"), icon: "globe", keywords: qsTranslate("Main", "language region formats locale date number first day of week calendar text in images text recognition qr code"), also: "langue français french english anglais ocr"},
        {id: "default-apps", parent: "general", title: qsTranslate("Main", "Default Apps"), icon: "apps", keywords: qsTranslate("Main", "default apps web browser email mail reader terminal open documents with spreadsheets presentations pdf pictures music videos archives text code"), also: "ouvrir avec open with navigateur par défaut éditeur editor"},
        {id: "fonts", parent: "general", title: qsTranslate("Main", "Fonts"), icon: "document", keywords: qsTranslate("Main", "fonts font typeface install remove terminal monospace letters"), also: "police polices police de caractères typographie installer une police ttf otf caractères écriture", asks: ["police", "polices", "font"]},
        {id: "sharing", parent: "general", title: qsTranslate("Main", "Sharing"), icon: "transfer", keywords: qsTranslate("Main", "sharing remote login ssh server"), also: "partage"},
        {id: "accessibility-zoom", parent: "accessibility", title: qsTranslate("Main", "Zoom"), icon: "zoom-in", keywords: qsTranslate("Main", "accessibility magnify magnifier zoom level larger screen"), also: "loupe"},
        {id: "accessibility-display", parent: "accessibility", title: qsTranslate("Main", "Display"), icon: "eye", keywords: qsTranslate("Main", "accessibility contrast transparency text size larger pointer cursor size mouse large color colour outline fill find shake show clicks"), also: "taille du texte police font big text gros texte gros caractères caractères plus gros taille des caractères lire plus gros écrire plus gros agrandir le texte grandes lettres large print bigger text mal voir curseur contraste"},
        {id: "accessibility-motion", parent: "accessibility", title: qsTranslate("Main", "Motion"), icon: "motion", keywords: qsTranslate("Main", "accessibility reduce motion animations"), also: "reduced motion animation"},
        {id: "accessibility-alerts", parent: "accessibility", title: qsTranslate("Main", "Alerts"), icon: "flag", keywords: qsTranslate("Main", "accessibility hearing deaf alert sound flash screen edge visual alert"), also: ""},
        {id: "accessibility-keyboard", parent: "accessibility", title: qsTranslate("Main", "Keyboard"), icon: "keyboard", keywords: qsTranslate("Main", "accessibility sticky keys slow keys"), also: "key repeat répétition des touches"},
        {id: "accessibility-screen-reader", parent: "accessibility", title: qsTranslate("Main", "Screen Reader"), icon: "speaker", keywords: qsTranslate("Main", "accessibility screen reader speech voice read aloud blind orca"), also: "lecteur d’écran aveugle non-voyant malvoyant cécité voix synthèse vocale lire l’écran lire à voix haute text to speech tts narrator talkback voiceover braille", asks: ["lecteur d’écran", "screen reader", "aveugle", "blind"]},
        {id: "privacy-location", parent: "privacy", title: qsTranslate("Main", "Location Services"), icon: "location", keywords: qsTranslate("Main", "privacy location where apps allow"), also: "gps position géolocalisation"},
        {id: "privacy-background", parent: "privacy", title: qsTranslate("Main", "Background Apps"), icon: "background", keywords: qsTranslate("Main", "privacy background apps running allow"), also: ""},
        {id: "privacy-camera", parent: "privacy", title: qsTranslate("Main", "Camera"), icon: "camera", keywords: qsTranslate("Main", "privacy camera webcam video apps allow"), also: ""},
        {id: "privacy-screenshots", parent: "privacy", title: qsTranslate("Main", "Screenshots"), icon: "capture-screen", keywords: qsTranslate("Main", "privacy screenshots capture screen at any time apps allow"), also: "capture d’écran screen capture"},
        {id: "privacy-wallpaper", parent: "privacy", title: qsTranslate("Main", "Wallpaper Changes"), icon: "paintbrush", keywords: qsTranslate("Main", "privacy change wallpaper apps allow"), also: ""},
        {id: "privacy-remote-desktop", parent: "privacy", title: qsTranslate("Main", "Remote Desktop"), icon: "remote-desktop", keywords: qsTranslate("Main", "privacy remote desktop control saved choices"), also: ""},
        {id: "privacy-screen-sharing", parent: "privacy", title: qsTranslate("Main", "Screen Sharing"), icon: "screen-share", keywords: qsTranslate("Main", "privacy screen sharing recording window saved choices"), also: ""},
        {id: "privacy-agents", parent: "privacy", title: qsTranslate("Main", "Agents"), icon: "wrench", keywords: qsTranslate("Main", "privacy agents model claude code codex mcp allow"), also: "agent ia intelligence artificielle ai assistant"}
    ];
}

// The settings people ask for by their own name, not by their page's (audit 2, A2b-20, A2b-26, A13-13, A13-14): each has its own line in
// the results, before the pages that only mention it. `parent` is its page; the id is "<page>#<place>": Settings opens the page, then goes
// to that row and marks it, or opens that sheet (apps/settings Main.qml, openPlace). Never in the sidebar without a search.
function places() {
    return [
        {id: "network#airplane", parent: "network", title: qsTranslate("Main", "Airplane Mode"), icon: "airplane", keywords: qsTranslate("Main", "airplane flight mode turn radios off"), also: "mode avion vol couper le wifi couper les ondes"},
        {id: "notifications#day", parent: "notifications", title: qsTranslate("Main", "Your Day"), icon: "sun", keywords: qsTranslate("Main", "your day briefing agenda tasks weather morning notification remind event meeting"), also: "point du jour ma journée résumé rappel réunion briefing"},
        {id: "windows#groups", parent: "windows", title: qsTranslate("Main", "Work Groups"), icon: "overview", keywords: qsTranslate("Main", "work groups sort windows desktops by kind of work development communication research"), also: "trier ranger fenetres groupes de travail"},
        {id: "wallpaper#screen-saver", parent: "wallpaper", title: qsTranslate("Main", "Screen Saver"), icon: "sparkle", keywords: qsTranslate("Main", "screen saver pictures clouds clock when inactive"), also: "screensaver économiseur d’écran"},
        {id: "search#clipboard", parent: "search", title: qsTranslate("Main", "Clipboard History"), icon: "clipboard", keywords: qsTranslate("Main", "clipboard history copied items copy paste"), also: "presse-papiers historique copier coller clipboard manager"},
        {id: "jose#aloud", parent: "jose", title: qsTranslate("Main", "Read Answers Aloud"), icon: "speaker", keywords: qsTranslate("Main", "josé voice speech read out loud listen"), also: "voix haute lire écouter synthèse vocale parler tts text to speech"},
        {id: "jose#affairs", parent: "jose", title: qsTranslate("Main", "What José May Look Through"), icon: "lock-fill", keywords: qsTranslate("Main", "josé my memos messages notifications look through private"), also: "mes mémos mes messages mes notifications chercher fouiller vie privée"},
        {id: "users#password", parent: "users", title: qsTranslate("Main", "Change My Password"), icon: "lock-fill", keywords: qsTranslate("Main", "change my password login new password"), also: "mot de passe changer modifier mot de passe oublié password", asks: ["mot de passe", "password", "mon mot de passe", "my password"]},
        {id: "users#add", parent: "users", title: qsTranslate("Main", "Add an Account"), icon: "people", keywords: qsTranslate("Main", "add account new user person"), also: "ajouter un compte nouveau compte créer un compte utilisateur new user"},
        {id: "printers#scan", parent: "printers", title: qsTranslate("Main", "Scan a Document"), icon: "printer", keywords: qsTranslate("Main", "scan scanner document paper pdf"), also: "scanner numériser numérisation numériseur scan", asks: ["scanner", "numériser", "scan"]},
        {id: "users#internet-accounts", parent: "users", title: qsTranslate("Main", "Mail Accounts"), icon: "people", keywords: qsTranslate("Main", "internet accounts google microsoft mail"), also: "comptes internet compte google courrier mail messagerie online accounts", asks: ["compte google", "comptes internet", "google account"]},
        {id: "sharing#remote-desktop", parent: "sharing", title: qsTranslate("Main", "Remote Screen"), icon: "remote-desktop", keywords: qsTranslate("Main", "remote desktop screen control another computer vnc rdp"), also: "bureau à distance prendre la main à distance contrôler l’écran vnc rdp teamviewer remmina", asks: ["bureau à distance", "vnc", "rdp"]},
        {id: "mouse#pen", parent: "mouse", title: qsTranslate("Main", "Pen Tablet"), icon: "mouse", keywords: qsTranslate("Main", "pen tablet drawing stylus pressure"), also: "tablette graphique stylet wacom dessin huion", asks: ["tablette graphique", "stylet", "wacom"]},
        {id: "login#reopen", parent: "login", title: qsTranslate("Main", "Reopen My Apps"), icon: "list", keywords: qsTranslate("Main", "reopen apps windows last session at login"), also: "rouvrir mes apps rouvrir les applications rouvrir les fenêtres restaurer la session reprendre session restore windows", asks: ["rouvrir", "rouvrir les fenêtres", "rouvrir mes apps", "reopen windows"]},
        {id: "displays#color-profile", parent: "displays", title: qsTranslate("Main", "Colour Profile"), icon: "display", keywords: qsTranslate("Main", "colour profile icc calibration exact colours display"), also: "profil de couleur profil colorimétrique icc icm étalonnage calibrer l’écran color profile calibration hdr", asks: ["icc", "profil de couleur", "étalonnage", "calibrer"]},
        {id: "displays#rotation", parent: "displays", title: qsTranslate("Main", "Screen Rotation"), icon: "display", keywords: qsTranslate("Main", "screen rotation rotate turn portrait landscape tablet"), also: "rotation de l’écran tourner l’écran pivoter portrait paysage tablette rotation automatique auto rotate", asks: ["rotation", "tourner l’écran", "rotation automatique"]},
        {id: "displays#wireless", parent: "displays", title: qsTranslate("Main", "Wireless Display"), icon: "display", keywords: qsTranslate("Main", "wireless display television cast screen mirroring"), also: "écran sans fil télévision télé diffuser l’écran recopie d’écran chromecast google cast airplay apple tv miroir second écran sans câble", asks: ["écran sans fil", "chromecast", "airplay", "google cast", "télé", "wireless display"]},
        {id: "sharing#hotspot", parent: "sharing", title: qsTranslate("Main", "Share the Connection"), icon: "wifi-3", keywords: qsTranslate("Main", "share internet connection wi-fi hotspot access point other devices"), also: "partage de connexion partager internet partager la connexion point d’accès wifi hotspot tethering modem", asks: ["hotspot", "partage de connexion", "partager la connexion", "point d’accès"]},
        {id: "software-update#firmware", parent: "software-update", title: qsTranslate("Main", "Firmware"), icon: "arrow-down-circle", keywords: qsTranslate("Main", "firmware update bios uefi fwupd"), also: "micrologiciel micrologiciels mise à jour du bios mettre à jour le bios firmware", asks: ["bios", "micrologiciel", "firmware"]},
        {id: "software-update#snapshots", parent: "software-update", title: qsTranslate("Main", "System Snapshots"), icon: "clock", keywords: qsTranslate("Main", "system snapshot restore go back before an update"), also: "instantané instantanés revenir en arrière annuler une mise à jour restaurer le système point de restauration snapper restore point rollback", asks: ["instantané", "snapshot", "restaurer", "revenir en arrière", "point de restauration"]},
        {id: "accessibility-keyboard#on-screen", parent: "accessibility-keyboard", title: qsTranslate("Main", "On-Screen Keyboard"), icon: "keyboard", keywords: qsTranslate("Main", "on-screen keyboard virtual touch type with the pointer"), also: "clavier à l’écran clavier visuel clavier virtuel clavier tactile onscreen keyboard squeekboard", asks: ["clavier à l’écran", "clavier virtuel", "clavier visuel", "on-screen keyboard"]},
        {id: "accessibility#captions", parent: "accessibility", title: qsTranslate("Main", "Live Captions"), icon: "person", keywords: qsTranslate("Main", "live captions subtitles speech deaf"), also: "sous-titres sous-titrage direct transcription malentendant captions", asks: ["sous-titres", "captions", "subtitles"]},
        {id: "accessibility-display#color-filters", parent: "accessibility-display", title: qsTranslate("Main", "Colour Filters"), icon: "eye", keywords: qsTranslate("Main", "colour filters color blind blindness greyscale red green blue yellow"), also: "daltonien daltonienne daltonisme filtre de couleur niveaux de gris noir et blanc color filter deuteranopia protanopia tritanopia deutéranopie protanopie tritanopie grayscale", asks: ["daltonien", "daltonisme", "filtre de couleur", "filtres de couleur", "color blind", "colour blind"]},
        {id: "jose#kept", parent: "jose", title: qsTranslate("Main", "What José Keeps"), icon: "pin", keywords: qsTranslate("Main", "josé keeps remembers memory forget what she knows about me"), also: "ce que josé retient mémoire oublier souvenir ce que josé sait de moi"},
        {id: "jose#attext", parent: "jose", title: qsTranslate("Main", "Beside a Selected Text"), icon: "jose", keywords: qsTranslate("Main", "josé selection selected text correct explain translate softer buttons"), also: "josé texte sélectionné sélection corriger expliquer traduire plus doux boutons capsule"},
        {id: "jose#scarf", parent: "jose", title: qsTranslate("Main", "Her Headscarf"), icon: "jose", keywords: qsTranslate("Main", "josé headscarf colour portrait face"), also: "foulard de josé couleur du foulard visage portrait"},
        {id: "desktop#size", parent: "desktop", title: qsTranslate("Main", "Dock Size"), icon: "desktop", keywords: qsTranslate("Main", "dock size bigger smaller"), also: "taille du dock agrandir le dock rétrécir le dock dock plus grand dock plus petit", asks: ["taille du dock", "dock size"]},
        {id: "desktop#hide", parent: "desktop", title: qsTranslate("Main", "Hide the Dock Automatically"), icon: "desktop", keywords: qsTranslate("Main", "dock hide automatically show autohide"), also: "masquer le dock automatiquement cacher le dock", asks: ["masquer le dock", "cacher le dock", "hide the dock", "hide dock"]},
        {id: "accessibility-motion#reduce", parent: "accessibility-motion", title: qsTranslate("Main", "Reduce Motion"), icon: "motion", keywords: qsTranslate("Main", "reduce motion animations effects"), also: "réduire les animations réduire les mouvements moins d’animations effets", asks: ["animations", "réduire les animations"]},
        {id: "accessibility-display#contrast", parent: "accessibility-display", title: qsTranslate("Main", "Increase Contrast"), icon: "contrast", keywords: qsTranslate("Main", "increase contrast borders readable"), also: "augmenter le contraste contraste élevé high contrast", asks: ["contraste", "contrast"]},
        {id: "accessibility-display#pointer", parent: "accessibility-display", title: qsTranslate("Main", "Pointer Size"), icon: "mouse", keywords: qsTranslate("Main", "pointer cursor size bigger"), also: "taille du pointeur taille du curseur agrandir la souris gros curseur pointeur plus gros", asks: ["taille du pointeur", "taille du curseur", "pointer size", "cursor size"]},
        {id: "displays#night", parent: "displays", title: qsTranslate("Main", "Night Light"), icon: "moon", keywords: qsTranslate("Main", "night light warm colours evening blue light"), also: "éclairage nocturne lumière bleue couleurs chaudes le soir", asks: ["lumière bleue", "night light"]},
        {id: "displays#refresh", parent: "displays", title: qsTranslate("Main", "Refresh Rate"), icon: "display", keywords: qsTranslate("Main", "refresh rate hertz smooth"), also: "fréquence de rafraîchissement hertz hz fluidité 120 hz 144 hz", asks: ["hertz", "fréquence"]},
        {id: "battery#low-power", parent: "battery", title: qsTranslate("Main", "Low Power Mode"), icon: "battery", keywords: qsTranslate("Main", "low power mode save battery last longer"), also: "mode économie d’énergie économiser la batterie autonomie battery saver", asks: ["économiser la batterie", "autonomie"]},
        {id: "lock#after", parent: "lock", title: qsTranslate("Main", "Require the Password After Inactivity"), icon: "lock-fill", keywords: qsTranslate("Main", "lock automatically password inactivity minutes"), also: "verrouiller automatiquement verrouillage automatique délai mot de passe après inactivité", asks: ["verrouillage automatique"]},
        {id: "datetime#zone", parent: "datetime", title: qsTranslate("Main", "Time Zone"), icon: "clock", keywords: qsTranslate("Main", "time zone city travel"), also: "fuseau horaire décalage horaire timezone", asks: ["fuseau", "fuseau horaire", "time zone"]},
        {id: "language#primary", parent: "language", title: qsTranslate("Main", "Language of the System"), icon: "globe", keywords: qsTranslate("Main", "language system french english"), also: "langue du système changer la langue français anglais", asks: ["langue du système"]},
        {id: "sound#alert", parent: "sound", title: qsTranslate("Main", "Alert Sound"), icon: "bell", keywords: qsTranslate("Main", "alert sound beep"), also: "son d’alerte sonnerie bip", asks: ["son d’alerte", "alert sound"]},
        {id: "trackpad#tap", parent: "trackpad", title: qsTranslate("Main", "Tap to Click"), icon: "trackpad", keywords: qsTranslate("Main", "tap to click touchpad"), also: "toucher pour cliquer taper pour cliquer pavé tactile"},
        {id: "trackpad#scrolling", parent: "trackpad", title: qsTranslate("Main", "Natural Scrolling"), icon: "trackpad", keywords: qsTranslate("Main", "natural scrolling direction reverse touchpad"), also: "défilement naturel sens du défilement inverser le défilement"},
        {id: "mouse#scrolling", parent: "mouse", title: qsTranslate("Main", "Natural Scrolling"), icon: "mouse", keywords: qsTranslate("Main", "natural scrolling direction reverse wheel"), also: "défilement naturel sens du défilement inverser la molette", asks: ["défilement", "scrolling"]},
        {id: "accessibility-display#text-size", parent: "accessibility-display", title: qsTranslate("Main", "Text Size"), icon: "eye", keywords: qsTranslate("Main", "text size larger bigger letters"), also: "taille du texte taille des caractères gros caractères lire plus gros large print", asks: ["gros caractères", "taille des caractères", "large print", "bigger text"]}
    ];
}

// The places of the pages in `list`.
function placesOf(list) {
    return places().filter(p => list.some(q => q.id === p.parent));
}

// The pages in the form the matcher reads, kept while the list is the same.
function entriesOf(list) {
    return list.map(p => ({page: p, title: p.title, keywords: [p.keywords, p.also].concat(p.asks || [])}));
}

// The pages of `list` (pages(), or what a machine has of them) that answer the query, best first: [{page, score, typo}].
function matchPages(list, query) {
    return match(entriesOf(list), query).map(h => ({page: h.entry.page, score: h.score, typo: h.typo}));
}

// The pages a machine has: Battery with a laptop battery and Energy without one, Mouse and Trackpad where there is one.
function available(list, has) {
    return list.filter(p => (p.id !== "battery" || has.battery) && (p.id !== "energy" || !has.battery) && (p.id !== "mouse" || has.mouse)
        && (p.id !== "trackpad" || has.trackpad));
}

// Whether `id` names a page or a place (a stale or foreign id is never opened).
function known(id) {
    return typeof id === "string" && (pages().some(p => p.id === id) || places().some(p => p.id === id));
}
