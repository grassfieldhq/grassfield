.pragma library
.import "Ranking.js" as Ranking

// Find (ADR-0094 D-13, docs/specs/search.md "Find"): "the quote of last week" is read as words, what a file holds, a kind and a date, which
// Files' own search uses (ADR-0027). Pure, and no model: a list of words in English and French, both always read, whatever the session's
// language. What is not understood stays a word to look for in the names.

// More characters or words than this are not a sentence about a file.
const MAX_SENTENCE = 200;
const MAX_WORDS = 8;
// What `grassfield-files --search` may print: its 2000 files, one a line, and the last one.
const MAX_LINES = 2001;

const KINDS = {
    pdf: "pdf pdfs",
    image: "image images picture pictures pic pics photo photos photograph photographs photographie photographies screenshot screenshots screens",
    movie: "movie movies video videos film films clip clips",
    music: "music audio song songs musique musiques chanson chansons morceau morceaux",
    spreadsheet: "spreadsheet spreadsheets tableur tableurs tableau tableaux excel",
    presentation: "presentation presentations slideshow slideshows slides diaporama diaporamas powerpoint",
    archive: "archive archives zip zips",
    folder: "folder folders repertoire repertoires"
};
// The same in several words.
const LONG_KINDS = [[/ (?:captures? d ecran|captures? ecran) /, "image"], [/ feuilles? de calcul /, "spreadsheet"], [/ screen recordings? /, "movie"], [/ (?:audio recordings?|enregistrements? audio) /, "music"]];
// Beside "file" or "document" only: alone, these are words like others.
const TEXTS = new Set("word text texte".split(" "));
// The end of a name says a file is meant; it stays a word to look for, more exact than a kind.
const EXTENSIONS = new Set("docx odt rtf txt md epub xls xlsx ods csv ppt pptx odp png jpg jpeg gif webp heic svg tif tiff mp4 mkv mov avi webm mp3 wav flac ogg m4a tar rar 7z iso ics vcf".split(" "));
// A file of any kind. "Dossier" is both a folder and a file on someone in French: any kind, folders too.
const ANY = new Set("file files document documents doc docs fichier fichiers".split(" "));
const ANY_OR_FOLDER = new Set(["dossier", "dossiers"]);

// Words that say nothing of a file.
const STOP = new Set(("a an the my our your his her their this that these those of from in on at to for with by and or i we you it me m am is are was were be did do " +
    "where wheres which what who whose about like find looking get search s t some any all anything everything something please pls thanks thank hi hello can could would need want think dated " +
    "le la les l un une des du de d mon ma mes notre nos votre vos ton ta tes son sa ses leur leurs ce cet cette ces en dans sur au aux par pour avec et ou que qui qu " +
    "j je ai as a on nous vous tu il elle c est sont etait moi y trouve trouver retrouve retrouver cherche chercher montrer afficher ouvrir n " +
    "tout toute tous toutes bonjour salut merci svp stp s il te plait peux pouvez pourrais pourriez peut voudrais veux crois pense quel quels quelle quelles lequel laquelle lesquels lesquelles dont datant").split(" "));
// A verb at the start of a sentence, before "the", "my" or a kind; else a word like others ("affiche soldes", "open day").
const SHOW = new Set("show open look montre affiche ouvre".split(" "));
const SHOWN = new Set("the my our all me us le la les l mon ma mes notre nos ce cet cette ces tous toutes moi nous".split(" "));
// A sentence that begins so is a question about something else, for a calculator, a person or a model.
const QUESTION = new Set("what who why how when do does did can could should will would quoi pourquoi comment quand combien quel quelle quels quelles peux peut remind rappelle".split(" "));

// A question that asks for a file: "can you find", "peux-tu me retrouver"; "which file", "quelles photos".
const POLITE = new RegExp("^ (?:(?:hi|hello|please|bonjour|salut) )*(?:est ce que )?(?:(?:can|could|would) you|please (?:can|could) you|(?:tu )?(?:peux|pourrais)(?: tu)?|(?:vous )?(?:pouvez|pourriez)(?: vous)?) " +
    "(?=(?:(?:please|help|me|m|nous|us|to) )*(?:find|show|get|open|search|look|locate|trouver|retrouver|chercher|rechercher|montrer|afficher|ouvrir) )");
const WHICH = new Set("which what quel quelle quels quelles".split(" "));

// What a file holds: what follows these words, as it is written.
const ABOUT = "(?: de(?: la| l| les?)?| du| des| d)?";
const HOLDS = new RegExp(" (?:(?:that|which|it) (?:says?|contains?|mentions?|reads?|talks? about|speaks? (?:of|about))|saying|containing|mentioning|talking about|(?:where|in which) (?:it says|i (?:wrote|write|say|said|mention|mentioned|talk about|talked about))" +
    "|with the (?:words?|phrase|sentence|text)" +
    "|which (?:quotes?|cites?)|qui cite(?:nt)?|(?:that|which|it) has the (?:words?|phrase|sentence)|(?:qui|ou l on|ou on) (?:parle(?:nt)?" + ABOUT + "|dit|disent|contient|contiennent|mentionne(?:nt)?)|contenant|mentionnant|parlant d[eu]s?|avec (?:les?|la|l) (?:mots?|phrase|expression|texte|paroles)" +
    "|avec ecrit dedans|dans quel(?:le)?s? (?:fichiers?|documents?|notes?) j ai (?:ecrit|note|marque)|ou (?:(?:il )?y a|il est|c est) (?:ecrit|marque|note)|(?:ou|dans (?:lequel|laquelle|lesquels|lesquelles)) (?:figure(?:nt)?|on (?:lit|parle" + ABOUT + ")|il est question" + ABOUT + "|j ai (?:ecrit|note|marque)|je (?:parle|parlais)" + ABOUT + "|je (?:dis|mentionne)))" +
    "(?: (?:(?:the|le|la|les|l) )?(?:words?|phrase|sentence|mots?|expression)(?= .))? ");
// The same around it: "with a line "canteen"", "with remember the milk inside".
const HOLDS_QUOTED = / (?:with|where|has|have|avec|ou|qui a) (?:[^ \u0001]+ ){0,4}?(?=\u0001 )/;
const HOLDS_INSIDE = / (?:with|avec) (?!ecrit dedans )(?:the )?(.+?) ((?:written |ecrit )?(?:in it|inside|dedans|a l interieur|dans le texte|in the text|at the (?:top|bottom|end)|en (?:haut|bas))) /;
const ARTICLES = new Set("a an the le la les l un une des du de d".split(" "));

// What was done to the file at that date.
const RECEIVED = / (?:ai |i |we |on a )?((?:recu|fait|ajoute)e?s?|got|had) $/;
const DONE = [
    ["opened", /^(?:opened|viewed|watched|ouverte?s?|consultee?s?|regardee?s?)$/],
    ["created", /^(?:created|made|started|began|added|creee?s?|downloaded|received|telechargee?s?|commencee?s?)$/],
    // A picture taken or a page scanned: the file keeps that date when it is copied, where its creation is that of the copy.
    ["modified", /^(?:modified|changed|change|edited|updated|saved|written|wrote|worked|working|taken|shot|scanned|recorded|sent|signed|modifiee?s?|changee?s?|enregistree?s?|sauvegardee?s?|ecrite?s?|redigee?s?|prise?s?|scannee?s?|numerisee?s?|filmee?s?|envoyee?s?|signee?s?|notees?|retravaillee?s?)$/]
];
// What may stand between what a file holds and what was done to it: "… I opened in June".
const DONE_TAIL = new Set("i it we that which was j l ai que qui a on".split(" "));

const NUMBERS = {a: 1, an: 1, un: 1, une: 1, one: 1, two: 2, deux: 2, three: 3, trois: 3, four: 4, quatre: 4, five: 5, cinq: 5, six: 6, seven: 7, sept: 7,
    eight: 8, huit: 8, nine: 9, neuf: 9, ten: 10, dix: 10};
const MONTHS = ["january janvier jan", "february fevrier feb", "march mars", "april avril apr", "may mai", "june juin", "july juillet", "august aout aug", "september septembre sept",
    "october octobre oct", "november novembre nov", "december decembre dec"].map(m => m.split(" "));
// Sunday first, as Date.getDay().
const DAYS = ["sunday dimanche", "monday lundi", "tuesday mardi", "wednesday mercredi", "thursday jeudi", "friday vendredi", "saturday samedi"].map(d => d.split(" "));

const N = "(\\d{1,3}|" + Object.keys(NUMBERS).join("|") + ")";
const HOURS = "(?:hours?|minutes?|mins?|heures?|h)";
const TIME = "(?: (?:morning|afternoon|evening|night|matin|soir|apres midi|aprem))?";
const SEASONS = ["spring printemps", "summer ete", "autumn fall automne", "winter hiver"].map(n => n.split(" "));
const SEASON = "(" + SEASONS.map(n => n.join("|")).join("|") + ")";
const ORDER = {first: 1, "1": 1, "1st": 1, "1er": 1, premier: 1, second: 2, "2": 2, "2nd": 2, "2e": 2, "2eme": 2, deuxieme: 2, third: 3, "3": 3, "3rd": 3, "3e": 3, "3eme": 3, troisieme: 3,
    fourth: 4, last: 4, "4": 4, "4th": 4, "4e": 4, "4eme": 4, quatrieme: 4, dernier: 4};
const UNIT = "(days?|weeks?|months?|years?|jours?|semaines?|mois|ans?|annees?)";
const MONTH = "(" + MONTHS.map(m => m.join("|")).join("|") + ")";
const DAY = "(" + DAYS.map(d => d.join("|")).join("|") + ")";
const YEAR = "((?:19|20)\\d\\d)";
// The small words before a date, part of it; those of LINK say the file is of that date, where "the" and "on" may be about anything.
const LEAD = "(?:(?:of|from|in|on|the|during|over|within|back|de|du|d|la|le|les|l|en|dans|pendant|au|cours|ces|s) )*";
const LINK = / (?:of|from|in|during|over|within|since|before|after|de|du|d|en|dans|pendant|cours|depuis|avant|apres) /;

function _day(y, m, d) {
    return new Date(y, m, d);
}

function _add(date, days) {
    return new Date(date.getFullYear(), date.getMonth(), date.getDate() + days);
}

function _iso(date) {
    const two = n => (n < 10 ? "0" : "") + n;
    return date.getFullYear() + "-" + two(date.getMonth() + 1) + "-" + two(date.getDate());
}

function _unit(word) {
    return /^(?:d|j)/.test(word) ? "days" : /^(?:w|s)/.test(word) ? "weeks" : /^m/.test(word) ? "months" : "years";
}

function _number(word) {
    return NUMBERS[word] ?? Number(word);
}

// A real day of the calendar, or null ("31 June").
function _real(y, m, d) {
    const date = _day(y, m, d);
    return m >= 0 && m < 12 && date.getMonth() === m && date.getDate() === d ? date : null;
}

// The dates a sentence can name, each [pattern, (match, ctx) => {from, to, key (its text in words), op}]: whole days, both included. `op`: the rule of Files
// that says the same in its own words. `ctx`: {now, today, weekStart (0 = Sunday), monthFirst ("6/12" is 12 June), south (the seasons of the south)}. First match first.
const DATES = [
    [new RegExp("(?:avant hier|the day before yesterday)"), (m, c) => ({from: _add(c.today, -2), to: _add(c.today, -2), key: "day"})],
    [new RegExp("(?:today|aujourd hui|this (?:morning|afternoon|evening)|tonight|ce matin|ce soir|cet(?:te)? (?:apres midi|aprem))"), (m, c) => ({from: c.today, to: c.today, key: "today", op: "today"})],
    [new RegExp("(?:yesterday" + TIME + "|last night|hier" + TIME + ")"), (m, c) => ({from: _add(c.today, -1), to: _add(c.today, -1), key: "yesterday", op: "yesterday"})],
    [new RegExp("(?:" + N + " " + UNIT + " ago|il y a " + N + " " + UNIT + ")"), (m, c) => {
        const n = _number(m[1] ?? m[3]);
        const unit = _unit(m[2] ?? m[4]);
        const t = c.today;
        if (unit === "days")
            return {from: _add(t, -n), to: _add(t, -n), key: "day"};
        if (unit === "weeks")
            return _week(c, -n);
        return unit === "months" ? _month(t.getFullYear(), t.getMonth() - n) : _year(t.getFullYear() - n);
    }],
    [new RegExp("(?:" + N + " " + HOURS + " ago|(?:half )?an hour ago|il y a (?:" + N + "|une demi) " + HOURS + ")"), (m, c) => {
        const n = _number(m[1] ?? m[2] ?? "1");
        const at = new Date(c.now.getTime() - n * (/ (?:min|minutes?|mins)(?: |$)/.test(m[0] + " ") ? 60 : 3600) * 1000);
        const day = _day(at.getFullYear(), at.getMonth(), at.getDate());
        return {from: day, to: day, key: "day"};
    }],
    [new RegExp("(?:(week|month|year) before last|(?:avant derniere?) (semaine|mois|annee))"), (m, c) => {
        const unit = _unit(m[1] ?? m[2]);
        return unit === "weeks" ? _week(c, -2) : unit === "months" ? _month(c.today.getFullYear(), c.today.getMonth() - 2) : _year(c.today.getFullYear() - 2);
    }],
    [new RegExp("(?:(?:in|from|of|over|during|since|before|after|au|en|pendant|depuis|avant|apres) (?:(?:the|l|le) )?" + SEASON + "(?! " + YEAR + "| dernier| passe)|(last|this) " + SEASON + "|cet(?:te)? " + SEASON + "|ce " + SEASON + "|" + SEASON + " (?:dernier|passe)|" + SEASON + " " + YEAR + ")"), (m, c) =>
        _season(c, SEASONS.findIndex(names => names.indexOf(m[1] ?? m[4] ?? m[5] ?? m[6] ?? m[7] ?? m[8]) >= 0), m[9], m[3] === "last" || m[7] !== undefined)],
    [new RegExp("(?:(first|second|third|fourth|last) quarter|q([1-4])(?= " + YEAR + ")|([1-4](?:er|e|eme)?|premier|deuxieme|troisieme|quatrieme|dernier) trimestre)(?: (?:of |de )?" + YEAR + ")?"), (m, c) => {
        const first = 3 * (ORDER[m[1] ?? m[2] ?? m[4]] - 1);
        const said = m[5];
        const year = said !== undefined ? Number(said) : c.today.getFullYear() - (first > c.today.getMonth() ? 1 : 0);
        return {from: _day(year, first, 1), to: _day(year, first + 3, 0), key: "range"};
    }],
    [new RegExp("past (week|month|year)"), (m, c) => ({from: m[1] === "week" ? _add(c.today, -7) : _day(c.today.getFullYear() - (m[1] === "year" ? 1 : 0), c.today.getMonth() - (m[1] === "month" ? 1 : 0), c.today.getDate()),
        to: c.today, key: "since", op: "within-last", unit: m[1] + "s", value: "1"})],
    [new RegExp("(?:(?:last|past) " + N + " " + UNIT + "|" + N + " (?:derniers?|dernieres?) " + UNIT + ")"), (m, c) => {
        const n = _number(m[1] ?? m[3]);
        const unit = _unit(m[2] ?? m[4]);
        const t = c.today;
        const from = unit === "months" ? _day(t.getFullYear(), t.getMonth() - n, t.getDate()) : unit === "years" ? _day(t.getFullYear() - n, t.getMonth(), t.getDate())
            : _add(t, unit === "weeks" ? -7 * n : -n);
        return {from: from, to: t, key: "since", op: "within-last", unit: unit, value: String(n)};
    }],
    [new RegExp("(?:this week|cette semaine)"), (m, c) => Object.assign(_week(c, 0), {key: "thisWeek", op: "this-week"})],
    [new RegExp("(?:this month|ce mois(?: ci)?)"), (m, c) => Object.assign(_month(c.today.getFullYear(), c.today.getMonth()), {key: "thisMonth", op: "this-month"})],
    [new RegExp("(?:this year|cette annee)"), (m, c) => Object.assign(_year(c.today.getFullYear()), {key: "thisYear", op: "this-year"})],
    [new RegExp("(?:(last|this) week ?end|week ?end (dernier|passe)|ce week ?end)"), (m, c) => {
        // Days since Saturday; said during a weekend, "the last one" is the one before it.
        const back = (c.today.getDay() + 1) % 7 + (c.today.getDay() % 6 === 0 && (m[1] === "last" || m[2] !== undefined) ? 7 : 0);
        const saturday = _add(c.today, -back);
        return {from: saturday, to: back === 0 ? saturday : _add(saturday, 1), key: "range"};
    }],
    [new RegExp("(?:(?:last|previous) week|semaine (?:derniere|passee|precedente))"), (m, c) => Object.assign(_week(c, -1), {key: "lastWeek"})],
    [new RegExp("(?:(?:last|previous) month|mois (?:dernier|passe|precedent))"), (m, c) => Object.assign(_month(c.today.getFullYear(), c.today.getMonth() - 1), {key: "lastMonth"})],
    [new RegExp("(?:(?:last|previous) year|an dernier|annee (?:derniere|passee|precedente))"), (m, c) => Object.assign(_year(c.today.getFullYear() - 1), {key: "lastYear"})],
    [new RegExp("(\\d{4})-(\\d{1,2})-(\\d{1,2})"), m => _exact(_real(Number(m[1]), Number(m[2]) - 1, Number(m[3])))],
    // With points only with its year: "2.1" is a version.
    [new RegExp("(\\d{1,2})(?:/(\\d{1,2})(?:/((?:19|20)?\\d\\d))?|[.](\\d{1,2})[.]((?:19|20)?\\d\\d))"), (m, c) => {
        const second = Number(m[2] ?? m[4]);
        const year = m[3] ?? m[5];
        const day = c.monthFirst ? second : Number(m[1]);
        const month = (c.monthFirst ? Number(m[1]) : second) - 1;
        return year !== undefined ? _exact(_real(year.length === 2 ? 2000 + Number(year) : Number(year), month, day)) : _exact(_last(c.today, month, day));
    }],
    [new RegExp("(?:(christmas day|jour de noel)|(christmas eve|(?:veille|reveillon) de noel)|(new year s day|jour de l an)|new year s eve|reveillon du jour de l an)"),
        (m, c) => _exact(m[1] !== undefined ? _last(c.today, 11, 25) : m[2] !== undefined ? _last(c.today, 11, 24) : m[3] !== undefined ? _last(c.today, 0, 1) : _last(c.today, 11, 31))],
    [new RegExp("(\\d{1,2})(?:st|nd|rd|th|er)? (?:of )?" + MONTH + "(?: " + YEAR + ")?"), (m, c) => _exact(_dated(c.today, m[2], Number(m[1]), m[3]))],
    [new RegExp(MONTH + " (\\d{1,2})(?:st|nd|rd|th)?(?: " + YEAR + ")?"), (m, c) => _exact(_dated(c.today, m[1], Number(m[2]), m[3]))],
    // "On the 18th": the last one that came.
    [new RegExp("(?:on|from|since|before|after) the (\\d{1,2})(?:st|nd|rd|th)"), (m, c) => {
        const day = Number(m[1]);
        const back = day > c.today.getDate() ? 1 : 0;
        return _exact(_real(_day(c.today.getFullYear(), c.today.getMonth() - back, 1).getFullYear(), (c.today.getMonth() - back + 12) % 12, day));
    }],
    [new RegExp("(?:last " + MONTH + "|" + MONTH + " (?:dernier|passe))"), (m, c) => _named(c.today, m[1] ?? m[2])],
    // A month alone is one after "in", "from", "en" or "de" (a name may hold "mars" or "may"), or with its year.
    [new RegExp("(?:(?:in|from|since|before|after|of|en|de|d|depuis|avant|apres|mois de|mois d) " + MONTH + "(?: " + YEAR + ")?|" + MONTH + " " + YEAR + ")"), (m, c) => {
        return _named(c.today, m[1] ?? m[3], m[2] ?? m[4]);
    }],
    [new RegExp("(?:last " + DAY + "|" + DAY + TIME + "(?: dernier| passe)?)"), (m, c) => {
        const day = DAYS.findIndex(names => names.indexOf(m[1] ?? m[2]) >= 0);
        const date = _add(c.today, -((c.today.getDay() - day + 6) % 7 + 1));
        return _exact(date);
    }],
    // A year alone is a word of the name ("invoice 2024"): only after one of these.
    [new RegExp("(?:in|from|since|before|after|than|que|year|en|de|depuis|avant|apres|annee) " + YEAR), m => _year(Number(m[1]))]
];

// A season of the calendar: of `year`, or the last one that began (that ended, when `over`). In the south they are the other way round.
function _season(c, season, year, over) {
    const starts = [[2, 20], [5, 21], [8, 23], [11, 21]];
    const [m, d] = starts[(season + (c.south ? 2 : 0)) % 4];
    const [em, ed] = starts[(season + (c.south ? 3 : 1)) % 4];
    const span = y => ({from: _day(y, m, d), to: _add(_day(em < m ? y + 1 : y, em, ed), -1), key: "range"});
    if (year !== undefined)
        return span(Number(year));
    const last = span(c.today.getFullYear());
    return (over ? last.to >= c.today : last.from > c.today) ? span(c.today.getFullYear() - 1) : last;
}

function _exact(date) {
    return date === null ? null : {from: date, to: date, key: "day"};
}

function _week(c, weeks) {
    const from = _add(c.today, -((c.today.getDay() - c.weekStart + 7) % 7) + 7 * weeks);
    return {from: from, to: _add(from, 6), key: "range"};
}

function _month(year, month) {
    return {from: _day(year, month, 1), to: _day(year, month + 1, 0), key: "month"};
}

// The month `name` of `year`, or the last one that began.
function _named(today, name, year) {
    const month = MONTHS.findIndex(names => names.indexOf(name) >= 0);
    return _month(year !== undefined ? Number(year) : today.getFullYear() - (month > today.getMonth() ? 1 : 0), month);
}

function _year(year) {
    return {from: _day(year, 0, 1), to: _day(year, 11, 31), key: "year"};
}

// The last such day of a year, today included.
function _last(today, month, day) {
    const date = _real(today.getFullYear(), month, day);
    return date !== null && date <= today ? date : _real(today.getFullYear() - 1, month, day);
}

function _dated(today, name, day, year) {
    const month = MONTHS.findIndex(names => names.indexOf(name) >= 0);
    return year !== undefined ? _real(Number(year), month, day) : _last(today, month, day);
}

const PATTERNS = DATES.map(d => new RegExp(" " + d[0].source + "(?= )"));
// The ends of "between … and …", where a month, a year or a day of the other end's month may stand alone.
const ENDS = DATES.concat([[new RegExp(MONTH + "(?: " + YEAR + ")?"), (m, c) => _named(c.today, m[1], m[2])], [new RegExp(YEAR), m => _year(Number(m[1]))]])
    .map(d => [new RegExp("^ (?:" + d[0].source + ") "), d[1]]);
const BETWEEN = new RegExp(" (?:between|entre|from|since|du|de|d|depuis|dates? du) (?:(?:the|le|la|l|mois de) )*(?=\\S)");
const AND = new RegExp(" (?:and|to|until|till|et|au|a|jusqu au|jusqu a|jusqu en) (?:(?:the|le|la|l|mois de) )*(?=\\S)", "g");
const WEEK_OF = new RegExp(" (?:(?:in|during|from|of|de|d|dans|pendant) )*(?:(?:the|la) )?(?:week|semaine) (?:of|starting|beginning|du|de) (?:(?:the|" + DAY + ") )*$");
const DAY_BEFORE = new RegExp(" (?:(since|depuis|before|avant|after|apres|older than|earlier than|newer than|later than|(?:plus )?(?:vieux|vieille|ancien|ancienne)s? que|(?:plus )?recente?s? que) )?" + LEAD + "(?:" + DAY + " )?$");

// One end of a range: the date `text` begins with, or null: {span, length (in `text`), year (whether it is said)}.
function _end(text, ctx) {
    for (const [re, make] of ENDS) {
        const m = re.exec(" " + text + " ");
        const span = m !== null ? make(m, ctx) : null;
        if (span !== null)
            return {span: span, length: m[0].length - 2, year: new RegExp(" (?:" + YEAR + ")|/\\d+/|-\\d\\d?-|[.]\\d+[.]").test(m[0])};
    }
    return null;
}

// "Between March and May", "du 3 au 14 août", "entre 2015 et 2018": as _date, or null.
function _between(line, ctx) {
    for (let at = 0; ;) {
        const open = BETWEEN.exec(line.slice(at));
        if (open === null)
            return null;
        const start = at + open.index + 1;
        const begin = at + open.index + open[0].length;
        AND.lastIndex = begin;
        for (let and = AND.exec(line); and !== null && and.index - begin < 30; and = AND.exec(line)) {
            const tail = line.slice(and.index + and[0].length).trim();
            const last = _end(tail, ctx);
            if (last === null)
                continue;
            const said = line.slice(begin, and.index);
            const year = last.span.to.getFullYear();
            let first = null;
            if (/^\d{1,2}(?:st|nd|rd|th|er)?$/.test(said) && last.span.key === "day")
                first = _exact(_real(year, last.span.from.getMonth(), Number(said.replace(/\D/g, ""))));
            else {
                const end = _end(said + (last.year && !/\d{4}/.test(said) && new RegExp("(?:^| )" + MONTH + "$").test(said) ? " " + year : ""), ctx);
                first = end !== null && end.length >= said.length ? end.span : null;
            }
            if (first === null)
                continue;
            // Both are the last one that came: the first may have to be the one before.
            let from = first.from;
            if (from > last.span.to)
                from = new RegExp("^" + DAY + "$").test(said) ? _add(from, -7) : _day(from.getFullYear() - 1, from.getMonth(), from.getDate());
            if (from > last.span.to || from > ctx.today)
                continue;
            return Object.assign({at: start, length: and.index + and[0].length + last.length - start, linked: true}, _rows({from: from, to: last.span.to, key: "range"}, ""));
        }
        at = start;
    }
}

// The first date of `line`, or null: {at, length (in `line`), linked (the file is said to be of that date), rows ([{attribute, op, unit, value}] without the
// attribute), label ({key, from, to})}.
function _date(line, ctx) {
    const range = _between(line, ctx);
    if (range !== null)
        return range;
    for (let i = 0; i < DATES.length; i++) {
        const found = PATTERNS[i].exec(line);
        if (found === null)
            continue;
        let span = DATES[i][1](found, ctx);
        if (span === null || span.from > ctx.today)
            continue;
        // The small words before it, and since, before or after: read backwards from it. A pattern may hold one itself ("since 2024").
        const start = found.index + 1;
        const said = found[0].slice(1);
        const before = line.slice(0, start);
        const week = span.key === "day" ? WEEK_OF.exec(before) : null;
        if (week !== null) {
            span = _week({today: span.from, weekStart: ctx.weekStart}, 0);
            return Object.assign({at: week.index + 1, length: start + said.length - week.index - 1, linked: true}, _rows(span, ""));
        }
        const lead = DAY_BEFORE.exec(before);
        const own = /^(since|depuis|before|avant(?! hier| derniere?)|after|apres) /.exec(said);
        // "Older than 2024": the pattern took "than" with the year.
        const than = /^(?:than|que) /.test(said) ? / (older|earlier|newer|later|(?:plus )?(?:vieux|vieille|ancien|ancienne|recente?)s?) $/.exec(before) : null;
        if (/^(?:than|que) /.test(said) && than === null)
            continue;
        const word = than !== null ? than[1] : own !== null ? own[1] : lead !== null ? lead[1] : undefined;
        const at = than !== null ? than.index + 1 : lead !== null ? lead.index + 1 : start;
        const how = word === undefined ? "" : /^(?:since|depuis)$/.test(word) ? "since" : /^(?:before|avant|older|earlier|(?:plus )?(?:vieux|vieille|ancien))/.test(word) ? "before" : "after";
        const linked = than !== null || LINK.test(line.slice(at - 1, start + 1)) || LINK.test(" " + said.split(" ")[0] + " ") || line.slice(start + said.length).startsWith(" s ");
        return Object.assign({at: at, length: start + said.length - at, linked: linked}, _rows(span, how));
    }
    return null;
}

function _rows(span, how) {
    const rule = (op, value) => ({op: op, unit: "", value: value});
    if (how === "since")
        return {rows: [rule("after", _iso(_add(span.from, -1)))], label: {key: "since", from: span.from, to: span.to}};
    if (how === "before")
        return {rows: [rule("before", _iso(span.from))], label: {key: "before", from: span.from, to: span.to}};
    if (how === "after")
        return {rows: [rule("after", _iso(span.to))], label: {key: "after", from: span.to, to: span.to}};
    const label = {key: span.key, from: span.from, to: span.to};
    if (span.op !== undefined)
        return {rows: [{op: span.op, unit: span.unit ?? "", value: span.value ?? ""}], label: label};
    if (span.from.getTime() === span.to.getTime())
        return {rows: [rule("exactly", _iso(span.from))], label: label};
    return {rows: [rule("after", _iso(_add(span.from, -1))), rule("before", _iso(_add(span.to, 1)))], label: label};
}

// The words of `text`: {from, to (in it), n (folded), quoted}. Quotes make one word of what they hold; a date in figures is one.
function _tokens(text) {
    const out = [];
    const re = /["“«]\s*([^"“”«»]+?)\s*["”»]|\d{4}-\d{1,2}-\d{1,2}(?![\w-])|(?:\d{1,2}\/\d{1,2}(?:\/\d{2,4})?|\d{1,2}\.\d{1,2}\.\d{2,4})(?![\w/])|[^\s'’"“”«»,;:!?()-]+/g;
    let m;
    while ((m = re.exec(text)) !== null) {
        const quoted = m[1] !== undefined;
        const inner = quoted ? m.index + m[0].indexOf(m[1]) : m.index;
        const word = quoted ? m[1] : m[0].replace(/[.…]+$/, "");
        if (word !== "")
            out.push({from: inner, to: inner + word.length, n: quoted ? "\u0001" : Ranking.norm(word), quoted: quoted});
    }
    return out;
}

// What `query` says of a file, or null when it is not a sentence about one: {words ([…] of the name, as written), holds (a phrase it holds, ""),
// kind (a kind of Files, "" for any), folders (folders are results too), date ({attribute, rows, label} or null), sure (more than a kind and words, or
// words and a date, which may be the name of an app or something to do on that day)}. `ctx`: {now (a Date), weekStart, monthFirst}.
function read(query, ctx) {
    const text = String(query).trim();
    if (text.length > MAX_SENTENCE || /^[=/~-]/.test(text))
        return null;
    // A calculation, or a number.
    if (/^[\d\s.,:+*/×÷^%()=x-]*$/i.test(text))
        return null;
    let tokens = _tokens(text);
    const today = new Date(ctx.now.getFullYear(), ctx.now.getMonth(), ctx.now.getDate());
    const c = {today: today, weekStart: ctx.weekStart, monthFirst: ctx.monthFirst === true, south: ctx.south === true, now: ctx.now};
    const line = list => " " + list.map(t => t.n).join(" ") + " ";
    // The words from `at`, `length` characters long, of the line of `list`.
    const cut = (list, at, length) => {
        let pos = 1;
        return list.filter(t => {
            const start = pos;
            pos += t.n.length + 1;
            return start >= at && start < at + length;
        });
    };
    const without = (list, gone) => list.filter(t => gone.indexOf(t) < 0);
    const asked = POLITE.exec(line(tokens));
    if (asked !== null)
        tokens = without(tokens, cut(tokens, 1, asked[0].length - 1));
    // "Où est passée la lettre": gone, not past.
    const lost = /^ ou (?:est|sont) passee?s? /.exec(line(tokens));
    if (lost !== null)
        tokens = without(tokens, cut(tokens, 1, lost[0].length - 2));
    if (tokens.length > 1 && SHOW.has(tokens[0].n) && (SHOWN.has(tokens[1].n) || _isKind(tokens[1].n)))
        tokens.shift();
    if (tokens.length < 2 || QUESTION.has(tokens[0].n) && !(WHICH.has(tokens[0].n) && _isKind(tokens[1].n)))
        return null;

    let date = _date(line(tokens), c);
    const dated = date !== null ? cut(tokens, date.at, date.length) : [];
    // What it holds: everything after the words that say so, but the date.
    let holds = "";
    const inside = HOLDS_INSIDE.exec(line(tokens));
    if (inside !== null) {
        // The words after it say where: they are no part of it.
        const all = cut(tokens, inside.index + 1, inside[0].length - 2);
        const where = cut(tokens, inside.index + inside[0].length - 1 - inside[2].length, inside[2].length);
        const held = without(all, where).slice(inside[0].startsWith(" with the ") ? 2 : 1);
        while (held.length > 1 && !held[0].quoted && /^(?:words?|phrase|sentence|mots?|phrases?|expression|written|ecrit|marque|the|le|la|les)$/.test(held[0].n))
            held.shift();
        holds = text.slice(held[0].from, held[held.length - 1].to);
        tokens = without(tokens, all);
        if (date !== null && all.some(t => dated.indexOf(t) >= 0))
            date = null;
    }
    const marker = holds !== "" ? null : HOLDS.exec(line(tokens)) ?? HOLDS_QUOTED.exec(line(tokens));
    if (marker !== null) {
        const said = cut(tokens, marker.index + 1, marker[0].length - 2);
        const last = tokens.indexOf(said[said.length - 1]);
        let rest = tokens.slice(last + 1);
        // One phrase, as it is written: it ends where the date begins.
        const from = rest.findIndex(t => dated.indexOf(t) < 0);
        const to = rest.findIndex((t, i) => i > from && dated.indexOf(t) >= 0);
        let held = rest.slice(from < 0 ? rest.length : from, to < 0 ? rest.length : to);
        // "That says June 2025": the date is what it says.
        if (held.length === 0 && rest.length > 0) {
            held = rest;
            date = null;
        }
        // "Où il y a marqué rhubarbe dedans".
        for (const end of [["dedans"], ["inside"], ["in", "it"], ["a", "l", "interieur"]]) {
            if (held.length > end.length && end.every((w, i) => held[held.length - end.length + i].n === w)) {
                rest = without(rest, held.slice(-end.length));
                held = held.slice(0, -end.length);
            }
        }
        // "…, I opened it in June", "…, je crois que c'était en février": what is said of the date is no part of it.
        if (date !== null && dated.length > 0 && held.length > 0 && dated[0].from > held[held.length - 1].from) {
            const small = t => !t.quoted && (STOP.has(t.n) || DONE.some(d => d[1].test(t.n)));
            const pause = (t, i) => i > 0 && text.slice(held[i - 1].to, t.from).indexOf(",") >= 0;
            const tail = held.findIndex((t, i) => i > 0 && (pause(t, i) || DONE.some(d => d[1].test(t.n))) && held.slice(i).every(small));
            if (tail > 0) {
                held = held.slice(0, tail);
                while (held.length > 1 && !held[held.length - 1].quoted && DONE_TAIL.has(held[held.length - 1].n))
                    held.pop();
            }
        }
        while (held.length > 1 && !held[0].quoted && ARTICLES.has(held[0].n))
            held.shift();
        if (held.length > 0) {
            const end = held[0].quoted ? held[0] : held[held.length - 1];
            holds = text.slice(held[0].from, end.to);
            tokens = tokens.slice(0, tokens.indexOf(said[0])).concat(rest.filter(t => t.from > end.from));
        }
    }
    if (date !== null)
        tokens = without(tokens, dated);

    let attribute = "modified";
    let done = false;
    if (date !== null) {
        for (const t of tokens) {
            const what = t.quoted ? undefined : DONE.find(d => d[1].test(t.n));
            if (what !== undefined) {
                attribute = what[0];
                done = true;
                // "Last modified".
                const last = tokens[tokens.indexOf(t) - 1];
                tokens = without(tokens, last !== undefined && last.n === "last" ? [last, t] : [t]);
                break;
            }
        }
        // "Que j'ai reçu", "reçue en mars": received. "Un reçu" is a receipt.
        const before = dated.length > 0 ? tokens.filter(t => t.from < dated[0].from) : [];
        const got = RECEIVED.exec(line(before));
        if (got !== null && before.length > 1 && !/ (?:un|le|ce|mon|du|des|les|mes) (?:recu|fait)s? $/.test(line(before))) {
            attribute = "created";
            done = true;
            tokens = without(tokens, cut(before, got.index + 1, got[0].length - 2));
        }
    }

    let kind = "";
    let any = false;
    let folders = false;
    for (const [re, name] of LONG_KINDS) {
        const long = re.exec(line(tokens));
        if (long !== null && kind === "") {
            kind = name;
            tokens = without(tokens, cut(tokens, long.index + 1, long[0].length - 2));
        }
    }
    // "Demo songs zip": the last word is the kind.
    const zip = tokens.length > 2 && /^(?:zip|pdf)$/.test(tokens[tokens.length - 1].n) ? tokens.length - 1 : -1;
    const first = kind !== "" ? -1 : zip >= 0 ? zip : tokens.findIndex((t, i) => !t.quoted && (_isKind(t.n) || holds !== "" && i === 0 && TEXTS.has(t.n) || TEXTS.has(t.n) && _isAny(tokens[i + 1])) && !/^tableau de bord$/.test(tokens.slice(i, i + 3).map(u => u.n).join(" ")));
    if (first >= 0) {
        const t = tokens[first];
        const next = tokens[first + 1] !== undefined && !tokens[first + 1].quoted ? tokens[first + 1] : null;
        const gone = [t];
        const own = _kind(t.n) || (TEXTS.has(t.n) ? "document" : "");
        const beside = next !== null ? _kind(next.n) || (ANY.has(t.n) && TEXTS.has(next.n) ? "document" : "") : "";
        if (own !== "" && own !== "folder" && beside === "folder") {
            // "The photos folder": a folder of that name.
            kind = "folder";
            gone[0] = next;
        } else {
            // "PDF file", "zip archive", "fichier Excel": one kind, in two words.
            kind = own !== "" ? own : ANY.has(t.n) ? beside : "";
            if (next !== null && (own !== "" && (ANY.has(next.n) || beside === own) || own === "" && kind !== ""))
                gone.push(next);
        }
        any = kind === "";
        folders = kind === "folder" || any && ANY_OR_FOLDER.has(t.n);
        tokens = without(tokens, gone);
    }

    if (kind === "" && !any)
        any = tokens.length > 1 && tokens.some(t => !t.quoted && EXTENSIONS.has(t.n));
    // "Devis cuisine avril": of that month, or a name that says so, which Documents looks for as it is written.
    const last = tokens[tokens.length - 1];
    if (date === null && holds === "" && kind === "" && !any && tokens.length > 1 && !last.quoted && new RegExp("^" + MONTH + "$").test(last.n) && !/^\d+$/.test(tokens[tokens.length - 2].n)) {
        date = Object.assign({linked: false}, _rows(_named(today, last.n), ""));
        tokens = without(tokens, [last]);
    }

    const words = [];
    for (const t of tokens) {
        if (t.quoted)
            words.push(...text.slice(t.from, t.to).split(/\s+/));
        else if (!STOP.has(t.n) && t.n !== "\u0001")
            words.push(text.slice(t.from, t.to));
    }
    if (words.length > MAX_WORDS || date === null && holds === "" && (kind === "" && !any || words.length === 0) || holds === "" && kind === "" && !any && !done && words.length === 0)
        return null;
    return {words: words, holds: holds, kind: kind, folders: folders, date: date === null ? null : {attribute: attribute, rows: date.rows, label: date.label}, sure: holds !== "" || date !== null && (date.linked || done || kind !== "" || any)};
}

// The kind `word` names, "" for none.
function _kind(word) {
    return Object.keys(KINDS).find(k => KINDS[k].split(" ").indexOf(word) >= 0) ?? "";
}

function _isAny(token) {
    return token !== undefined && !token.quoted && (ANY.has(token.n) || ANY_OR_FOLDER.has(token.n));
}

function _isKind(word) {
    return _kind(word) !== "" || ANY.has(word) || ANY_OR_FOLDER.has(word);
}

// The rules of Files' search, in the order of its rows.
function rules(find) {
    const out = [];
    if (find.holds !== "")
        out.push({attribute: "contents", op: "contains", unit: "", value: find.holds});
    if (find.kind !== "")
        out.push({attribute: "kind", op: "is", unit: "", value: find.kind});
    else if (!find.folders)
        out.push({attribute: "kind", op: "is-not", unit: "", value: "folder"});
    for (const r of find.date !== null ? find.date.rows : [])
        out.push(Object.assign({attribute: find.date.attribute}, r));
    return out;
}

// The location of the search in Files (apps/files/src/searchlogic.h).
function location(find) {
    return "grassfield-search:/?q=" + encodeURIComponent(find.words.join(" ")) + rules(find).map(r => "&c=" + encodeURIComponent([r.attribute, r.op, r.unit, r.value].join(":"))).join("");
}

// The filters in words, for the row: "quote · PDF · Modified last week". `words`: the texts (Search.qml); `day`, `month`: how a date is written.
function describe(find, words, day, month) {
    const out = [];
    if (find.words.length > 0)
        out.push(find.words.join(" "));
    if (find.holds !== "")
        out.push(words.holds.arg(find.holds));
    if (find.kind !== "")
        out.push(words.kinds[find.kind]);
    if (find.date !== null) {
        const l = find.date.label;
        const text = l.key === "month" ? words.in.arg(month(l.from)) : l.key === "year" ? words.in.arg(String(l.from.getFullYear())) : l.key === "range" ? words.range.arg(day(l.from)).arg(day(l.to))
            : l.key === "day" ? words.day.arg(day(l.from)) : words[l.key].indexOf("%1") >= 0 ? words[l.key].arg(day(l.from)) : words[l.key];
        out.push(words[find.date.attribute].arg(text));
    }
    return out.join(" · ");
}

// One line of `grassfield-files --search`: {path, when} for a file, {lacks} for the last line, null for anything else.
function line(text) {
    let msg = null;
    try {
        msg = JSON.parse(text);
    } catch (e) {
        return null;
    }
    if (msg === null || typeof msg !== "object")
        return null;
    if (msg.done === true)
        return {lacks: Array.isArray(msg.lacks) ? msg.lacks.filter(l => typeof l === "string") : []};
    return typeof msg.path === "string" && msg.path.startsWith("/") ? {path: msg.path, when: typeof msg.when === "number" ? msg.when : 0} : null;
}

// Whether the seasons of `locale` ("en_AU") are those of the south.
function south(locale) {
    return /_(?:AU|NZ|ZA|LS|SZ|NA|BW|AR|CL|UY|PY|RE|NC|MU|MG)\b/.test(locale);
}

// The best `limit` paths of `files` ({path, when}): by name when the sentence has words of it, else the newest first, what a program made last.
function order(files, find, ctx, limit) {
    if (find.words.length > 0)
        return Ranking.rankFiles(files.map(f => f.path), find.words.join(" "), ctx, limit);
    const made = f => Ranking.locationAdjustment(f.path, ctx.home).reasons.indexOf("generated-path") >= 0 ? 1 : 0;
    return files.map(f => ({path: f.path, when: f.when, made: made(f)})).sort((a, b) => a.made - b.made || b.when - a.when).slice(0, limit).map(f => f.path);
}
