import QtQuick
import QtTest
import "../../shell/search/Find.js" as Find

// Find (ADR-0094 D-13, docs/specs/search.md "Find"): what a sentence about a file says, in English and in French, and the search of Files it becomes.
TestCase {
    name: "SearchFind"

    // Saturday 26 December 2026, in the evening.
    readonly property var now: new Date(2026, 11, 26, 21, 30)

    function read(query, ctx) {
        return Find.read(query, Object.assign({now: now, weekStart: 1, monthFirst: false}, ctx ?? {}));
    }

    // "words | rules" of a query: what Files is asked. "" when it is no sentence about a file.
    function asks(query, ctx) {
        const f = read(query, ctx);
        return f === null ? "" : f.words.join(" ") + " | " + Find.rules(f).map(r => [r.attribute, r.op, r.unit + r.value].filter(p => p !== "").join(" ")).join(", ");
    }

    // 360 sentences by people who had not seen the lists of words, three sets of 120 (tests/fixtures/find/sentences.json; docs/specs/search.md "Find"), with
    // what each author meant. A change of the reader may not read fewer of them.
    function test_sentences() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../fixtures/find/sentences.json"), false);
        xhr.send();
        const all = JSON.parse(xhr.responseText);
        compare(all.length, 360);
        const right = {1: 0, 2: 0, 3: 0};
        const wrong = [];
        let taken = 0;
        for (const s of all) {
            const f = Find.read(s.q, {now: new Date(2026, 11, 26, 14, 30), weekStart: 1, monthFirst: false});
            if (!s.file)
                taken += f !== null && f.sure ? 1 : 0;
            else if (meant(f, s))
                right[s.set]++;
            else
                wrong.push(s.q);
        }
        verify(right[1] >= 99 && right[2] >= 98 && right[3] >= 99, JSON.stringify([right, wrong]));
        verify(taken <= 1, "sentences that name no file, shown as one all the same: " + taken);
    }

    // Whether `f` is what the author of `s` meant: the same words (in any order, a name's end aside), phrase, kind and days.
    function meant(f, s) {
        if (f === null)
            return false;
        const plain = t => t.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/’/g, "'");
        const ends = {image: "png jpg jpeg gif webp heic", spreadsheet: "xlsx xls csv ods", document: "docx odt txt md rtf", text: "txt md docx", presentation: "pptx ppt odp",
            music: "mp3 wav flac ogg m4a", movie: "mp4 mkv mov avi webm", archive: "7z rar tar"};
        const isEnd = w => (ends[s.kind] ?? "").split(" ").indexOf(w.toLowerCase()) >= 0;
        const set = list => plain(list.join(" ")).split(/[\s-]+/).filter((w, i, a) => w !== "" && a.indexOf(w) === i).sort().join(" ");
        const said = (s.words ?? "").split(" ");
        const ended = f.kind === "" && f.words.some(isEnd);
        const phrase = t => plain(t).replace(/^(?:the|a|an|le|la|les|un|une|des|du|de la|l'|de)\b ?/, "").trim();
        const kinds = [s.kind ?? ""].concat(s.kind === "document" || s.kind === "text" ? ["", "document"] : []);
        if (set(ended ? f.words.filter(w => !isEnd(w)) : f.words) !== set(ended ? said.filter(w => !isEnd(w)) : said) || phrase(f.holds) !== phrase(s.holds ?? ""))
            return false;
        if (!ended && kinds.indexOf(f.kind) < 0 && !(s.kind === "folder" && f.folders))
            return false;
        // The days Files keeps, first and last; the last ones of a period that is not over are to come.
        const days = {today: ["2026-12-26", "2026-12-26"], yesterday: ["2026-12-25", "2026-12-25"], "this-week": ["2026-12-21", ""], "this-month": ["2026-12-01", ""], "this-year": ["2026-01-01", ""]};
        const next = (d, n) => Find._iso(Find._add(new Date(d + "T12:00:00"), n));
        let from = "";
        let to = "";
        for (const r of f.date !== null ? f.date.rows : []) {
            if (r.op === "within-last")
                return (s.from ?? "") !== "";
            if (days[r.op] !== undefined)
                [from, to] = days[r.op];
            else if (r.op === "exactly")
                from = to = r.value;
            else if (r.op === "after")
                from = next(r.value, 1);
            else
                to = next(r.value, -1);
        }
        const open = d => d === undefined || d === "" || d >= "2026-12-26" ? "" : d;
        const attribute = f.date !== null ? f.date.attribute : "";
        return from === (s.from ?? "") && open(to) === open(s.to) && (attribute === (s.attribute ?? "") || attribute === "modified" && /pris|taken|scann|enregistr|record/.test(plain(s.q)));
    }

    function test_theSentenceOfTheAdr() {
        const week = "kind is-not folder, modified after 2026-12-13, modified before 2026-12-21";
        compare(asks("the quote of last week"), "quote | " + week);
        compare(asks("le devis de la semaine dernière"), "devis | " + week);
        compare(asks("Où est le devis de la semaine dernière ?"), "devis | " + week);
        compare(asks("the quote of last week", {weekStart: 0}), "quote | kind is-not folder, modified after 2026-12-12, modified before 2026-12-20");
    }

    function test_dates_data() {
        return [
            {en: "notes from today", fr: "notes d'aujourd'hui", rules: "modified today"},
            {en: "yesterday's notes", fr: "notes d’hier", rules: "modified yesterday"},
            {en: "notes from last night", fr: "notes hier soir", rules: "modified yesterday"},
            {en: "notes from the day before yesterday", fr: "notes d'avant-hier", rules: "modified exactly 2026-12-24"},
            {en: "notes from 3 days ago", fr: "notes d'il y a trois jours", rules: "modified exactly 2026-12-23"},
            {en: "notes from two weeks ago", fr: "notes d'il y a 2 semaines", rules: "modified after 2026-12-06, modified before 2026-12-14"},
            {en: "notes from a month ago", fr: "notes d'il y a un mois", rules: "modified after 2026-10-31, modified before 2026-12-01"},
            {en: "notes of the last 10 days", fr: "notes des dix derniers jours", rules: "modified within-last days10"},
            {en: "notes over the past two months", fr: "notes des 2 derniers mois", rules: "modified within-last months2"},
            {en: "notes of this week", fr: "notes de cette semaine", rules: "modified this-week"},
            {en: "notes this month", fr: "notes de ce mois-ci", rules: "modified this-month"},
            {en: "notes of this year", fr: "notes de cette année", rules: "modified this-year"},
            {en: "last month's notes", fr: "notes du mois dernier", rules: "modified after 2026-10-31, modified before 2026-12-01"},
            {en: "notes of last year", fr: "notes de l'année dernière", rules: "modified after 2024-12-31, modified before 2026-01-01"},
            {en: "notes of last year", fr: "notes de l’an dernier", rules: "modified after 2024-12-31, modified before 2026-01-01"},
            {en: "notes from monday", fr: "notes de lundi", rules: "modified exactly 2026-12-21"},
            {en: "notes from last saturday", fr: "notes de samedi dernier", rules: "modified exactly 2026-12-19"},
            {en: "notes in June", fr: "notes de juin", rules: "modified after 2026-05-31, modified before 2026-07-01"},
            {en: "notes from may 2025", fr: "notes mai 2025", rules: "modified after 2025-04-30, modified before 2025-06-01"},
            {en: "notes from 2024", fr: "notes de 2024", rules: "modified after 2023-12-31, modified before 2025-01-01"},
            {en: "notes of the 12th of June", fr: "notes du 12 juin", rules: "modified exactly 2026-06-12"},
            {en: "notes of June 12, 2025", fr: "notes du 12 juin 2025", rules: "modified exactly 2025-06-12"},
            {en: "notes of 2025-06-12", fr: "notes du 12/06/2025", rules: "modified exactly 2025-06-12"},
            {en: "notes of December 30", fr: "notes du 30/12", rules: "modified exactly 2025-12-30"},
            {en: "notes since monday", fr: "notes depuis lundi", rules: "modified after 2026-12-20"},
            {en: "notes since June", fr: "notes depuis le mois de juin", rules: "modified after 2026-05-31"},
            {en: "notes before 2025", fr: "notes avant 2025", rules: "modified before 2025-01-01"},
            {en: "notes after June 12", fr: "notes après le 12 juin", rules: "modified after 2026-06-12"},
            {en: "notes from last weekend", fr: "notes du week-end dernier", rules: "modified after 2026-12-18, modified before 2026-12-21"},
            {en: "notes from an hour ago", fr: "notes d'il y a une heure", rules: "modified exactly 2026-12-26"},
            {en: "notes from 22 hours ago", fr: "notes d'il y a 22 heures", rules: "modified exactly 2026-12-25"},
            {en: "notes from 20 minutes ago", fr: "notes d'il y a 20 minutes", rules: "modified exactly 2026-12-26"},
            {en: "notes from the week before last", fr: "notes de l'avant-dernière semaine", rules: "modified after 2026-12-06, modified before 2026-12-14"},
            {en: "notes from Tuesday night", fr: "notes de mardi soir", rules: "modified exactly 2026-12-22"},
            {en: "notes from yesterday evening", fr: "notes d'hier après-midi", rules: "modified yesterday"},
            {en: "notes from last summer", fr: "notes de l'été dernier", rules: "modified after 2026-06-20, modified before 2026-09-23"},
            {en: "notes from this winter", fr: "notes de cet hiver", rules: "modified after 2026-12-20, modified before 2027-03-20"},
            {en: "notes from last winter", fr: "notes de l'hiver dernier", rules: "modified after 2025-12-20, modified before 2026-03-20"},
            {en: "notes from summer 2024", fr: "notes de l'été 2024", rules: "modified after 2024-06-20, modified before 2024-09-23"},
            {en: "notes from the first quarter of 2026", fr: "notes du 1er trimestre 2026", rules: "modified after 2025-12-31, modified before 2026-04-01"},
            {en: "notes from Q3 2025", fr: "notes du troisième trimestre 2025", rules: "modified after 2025-06-30, modified before 2025-10-01"},
            {en: "notes older than 2024", fr: "notes plus vieilles que 2024", rules: "modified before 2024-01-01"},
            {en: "notes newer than Monday", fr: "notes après lundi", rules: "modified after 2026-12-21"},
            {en: "notes over the summer", fr: "notes pendant l'été", rules: "modified after 2026-06-20, modified before 2026-09-23"},
            {en: "notes from last October", fr: "notes d'octobre dernier", rules: "modified after 2026-09-30, modified before 2026-11-01"},
            {en: "notes from the 18th", fr: "notes du 18 décembre", rules: "modified exactly 2026-12-18"},
            {en: "notes from the 28th", fr: "notes du 28 novembre", rules: "modified exactly 2026-11-28"},
            {en: "notes in the past month", fr: "notes du mois passé", en2: "modified within-last months1", rules: "modified after 2026-10-31, modified before 2026-12-01"},
            {en: "notes from the week of 5 October", fr: "notes de la semaine du lundi 5 octobre", rules: "modified after 2026-10-04, modified before 2026-10-12"},
            {en: "notes from Monday 9 November", fr: "notes du lundi 9 novembre", rules: "modified exactly 2026-11-09"},
            {en: "notes from Christmas Day", fr: "notes du jour de Noël", rules: "modified exactly 2026-12-25"},
            {en: "notes from Christmas Eve", fr: "notes de la veille de Noël", rules: "modified exactly 2026-12-24"},
            {en: "notes from New Year's Day", fr: "notes du jour de l'an", rules: "modified exactly 2026-01-01"},
            {en: "notes from New Year's Eve", fr: "notes du réveillon du jour de l'an", rules: "modified exactly 2025-12-31"},
            {en: "notes between March and May", fr: "notes entre mars et mai", rules: "modified after 2026-02-28, modified before 2026-06-01"},
            {en: "notes between 3 and 14 August", fr: "notes du 3 au 14 août", rules: "modified after 2026-08-02, modified before 2026-08-15"},
            {en: "notes from November to January", fr: "notes de novembre à janvier", rules: "modified after 2025-10-31, modified before 2026-02-01"},
            {en: "notes between 28 December and 3 January", fr: "notes entre le 28 décembre et le 3 janvier", rules: "modified after 2025-12-27, modified before 2026-01-04"},
            {en: "notes between March and May 2024", fr: "notes entre mars et mai 2024", rules: "modified after 2024-02-29, modified before 2024-06-01"},
            {en: "notes between 2015 and 2018", fr: "notes entre 2015 et 2018", rules: "modified after 2014-12-31, modified before 2019-01-01"},
            {en: "notes between 05/01/2026 and 20/02/2026", fr: "notes entre le 05/01/2026 et le 20/02/2026", rules: "modified after 2026-01-04, modified before 2026-02-21"},
            {en: "notes between Monday and Wednesday", fr: "notes entre lundi et mercredi", rules: "modified after 2026-12-20, modified before 2026-12-24"},
            {en: "notes from Friday to Tuesday", fr: "notes de vendredi à mardi", rules: "modified after 2026-12-17, modified before 2026-12-23"},
            {en: "notes from this weekend", fr: "notes de ce week-end", rules: "modified exactly 2026-12-26"}
        ];
    }

    function test_dates(row) {
        compare(asks(row.en), "notes | kind is-not folder, " + (row.en2 ?? row.rules), row.en);
        compare(asks(row.fr), "notes | kind is-not folder, " + row.rules, row.fr);
    }

    function test_theOrderOfADate() {
        compare(asks("notes from 6/12/2025", {monthFirst: true}), "notes | kind is-not folder, modified exactly 2025-06-12");
        compare(asks("notes from 6/12/2025"), "notes | kind is-not folder, modified exactly 2025-12-06");
        compare(asks("notes from 2025-06-12", {monthFirst: true}), "notes | kind is-not folder, modified exactly 2025-06-12");
    }

    function test_theSeasonsOfTheSouth() {
        verify(Find.south("en_AU") && Find.south("fr_RE") && !Find.south("fr_FR") && !Find.south("en_US") && !Find.south("C"));
        compare(asks("notes from last summer", {south: true}), "notes | kind is-not folder, modified after 2025-12-20, modified before 2026-03-20");
        compare(asks("notes from this summer", {south: true}), "notes | kind is-not folder, modified after 2026-12-20, modified before 2027-03-20");
        compare(asks("notes from last winter", {south: true}), "notes | kind is-not folder, modified after 2026-06-20, modified before 2026-09-23");
    }

    function test_theDateIsAboutWhatWasDone() {
        compare(asks("the report I opened yesterday"), "report | kind is-not folder, opened yesterday");
        compare(asks("le rapport que j'ai ouvert hier"), "rapport | kind is-not folder, opened yesterday");
        compare(asks("pdf downloaded today"), " | kind is pdf, created today");
        compare(asks("le pdf téléchargé aujourd'hui"), " | kind is pdf, created today");
        compare(asks("la facture que j'ai reçue hier"), "facture | kind is-not folder, created yesterday");
        compare(asks("le reçu d'hier"), "reçu | kind is-not folder, modified yesterday", "a receipt");
        compare(asks("photos modifiées hier"), " | kind is image, modified yesterday");
        compare(asks("the slides I made in November"), " | kind is presentation, created after 2026-10-31, created before 2026-12-01");
        compare(asks("la carte que j'ai faite hier"), "carte | kind is-not folder, created yesterday");
        compare(asks("photos prises hier"), " | kind is image, modified yesterday", "a copy keeps the date of the picture, not that of its creation");
        compare(asks("the contract I got on 12/09/2026"), "contract | kind is-not folder, created exactly 2026-09-12");
        compare(asks("attestation reçue en mars"), "attestation | kind is-not folder, created after 2026-02-28, created before 2026-04-01");
        compare(asks("grant budget last modified in june"), "grant budget | kind is-not folder, modified after 2026-05-31, modified before 2026-07-01");
        compare(asks("everything I opened today"), " | kind is-not folder, opened today");
        compare(asks("tout ce que j'ai ouvert ce matin"), " | kind is-not folder, opened today");
    }

    function test_kinds() {
        compare(asks("photos of last month"), " | kind is image, modified after 2026-10-31, modified before 2026-12-01");
        compare(asks("les photos de Léa"), "Léa | kind is image");
        compare(asks("captures d'écran d'hier"), " | kind is image, modified yesterday");
        compare(asks("la feuille de calcul budget"), "budget | kind is spreadsheet");
        compare(asks("vidéos vacances"), "vacances | kind is movie");
        compare(asks("budget folder"), "budget | kind is folder");
        compare(asks("the lease document"), "lease | kind is-not folder", "a document may be a PDF, a text or a scan");
        compare(asks("le dossier Lilas"), "Lilas | ", "a folder, or the file on someone");
        compare(asks("the photos folder of yesterday"), "photos | kind is folder, modified yesterday");
        compare(asks("the zip archive of the website"), "website | kind is archive");
        compare(asks("le fichier excel des dépenses"), "dépenses | kind is spreadsheet");
        compare(asks("le tableau des dépenses"), "dépenses | kind is spreadsheet");
        compare(asks("le tableau de bord d'hier"), "tableau bord | kind is-not folder, modified yesterday");
        compare(asks("demo songs zip"), "demo songs | kind is archive");
        compare(asks("shop logo png"), "shop logo png | kind is-not folder", "the end of the name is more exact than a kind");
        compare(asks("affiche soldes créée en janvier"), "affiche soldes | kind is-not folder, created after 2025-12-31, created before 2026-02-01");
        compare(asks("affiche du stage d'hier"), "affiche stage | kind is-not folder, modified yesterday");
        compare(asks("affiche les pdf d'hier"), " | kind is pdf, modified yesterday");
        compare(asks("word documents of yesterday"), " | kind is document, modified yesterday");
        compare(asks("the last word of yesterday"), "last word | kind is-not folder, modified yesterday");
    }

    function test_whatItHolds() {
        compare(asks("the file that says ten-year warranty"), " | contents contains ten-year warranty, kind is-not folder");
        compare(asks("le fichier qui parle de la garantie décennale"), " | contents contains garantie décennale, kind is-not folder");
        compare(asks("le bail contenant « l'état des lieux » de l'an dernier"), "bail | contents contains l'état des lieux, kind is-not folder, modified after 2024-12-31, modified before 2026-01-01");
        compare(asks("la note de la semaine dernière qui parle d'assurance"), "note | contents contains assurance, kind is-not folder, modified after 2026-12-13, modified before 2026-12-21");
        compare(asks("la note qui parle d'assurance de la semaine dernière"), "note | contents contains assurance, kind is-not folder, modified after 2026-12-13, modified before 2026-12-21");
        compare(asks("notes that mention June 2025"), "notes | contents contains June 2025, kind is-not folder", "the date is what they say");
        compare(asks("notes with the word \"May\""), "notes | contents contains May, kind is-not folder");
        compare(asks("pdf containing the word deductible"), " | contents contains deductible, kind is pdf");
        compare(asks("pdf contenant le mot franchise"), " | contents contains franchise, kind is pdf");
        compare(asks("le contrat où figure « période d'essai »"), "contrat | contents contains période d'essai, kind is-not folder");
        compare(asks("the text file where I wrote locker code"), " | contents contains locker code, kind is document");
        compare(asks("the spreadsheet with \"mileage\" in it"), " | contents contains mileage, kind is spreadsheet");
        compare(asks("recette où il y a marqué rhubarbe dedans"), "recette | contents contains rhubarbe, kind is-not folder");
        compare(asks("the document that has \"door code 4471\" in it"), " | contents contains door code 4471, kind is-not folder");
        compare(asks("fiche révision où y'a écrit théorème de Thalès"), "fiche révision | contents contains théorème de Thalès, kind is-not folder");
        compare(asks("dans quel fichier j'ai écrit elle referma la grille"), " | contents contains elle referma la grille, kind is-not folder");
        compare(asks("la note sur les stocks avec écrit dedans concentré rouge"), "note stocks | contents contains concentré rouge, kind is-not folder");
        compare(asks("article pdf qui cite « Bufo bufo »"), "article | contents contains Bufo bufo, kind is pdf");
        compare(asks("file with the words part no 7731 in it"), " | contents contains part no 7731, kind is-not folder");
        compare(asks("the note with remember the milk inside"), "note | contents contains remember the milk, kind is-not folder");
        compare(asks("le pdf de l'assurance dans lequel on lit « bris de glace »"), "assurance | contents contains bris de glace, kind is pdf");
        compare(asks("the lease that mentions Harrington Ltd, I opened it in June"), "lease | contents contains Harrington Ltd, kind is-not folder, opened after 2026-05-31, opened before 2026-07-01");
        compare(asks("le document qui parle de la fuite, je crois que c'était en février"), " | contents contains fuite, kind is-not folder, modified after 2026-01-31, modified before 2026-03-01");
    }

    function test_asked() {
        compare(asks("Can you find the pdf I opened on Tuesday?"), " | kind is pdf, opened exactly 2026-12-22");
        compare(asks("Peux-tu me retrouver la présentation d'octobre s'il te plaît ?"), " | kind is presentation, modified after 2026-09-30, modified before 2026-11-01");
        compare(asks("Which files did I change yesterday?"), " | kind is-not folder, modified yesterday");
        compare(asks("quelles photos de mai"), " | kind is image, modified after 2026-04-30, modified before 2026-06-01");
        compare(asks("où est passée la lettre d'hier"), "lettre | kind is-not folder, modified yesterday");
        for (const q of ["can you explain the photos of yesterday", "peux-tu résumer la note d'hier", "what is a pdf from yesterday", "quel temps hier", "remind me to file the motion on Monday", "rappelle-moi l'entretien de mardi"])
            compare(asks(q), "", q);
    }

    // What is not a sentence about a file, and names that hold the word of a kind or of a date.
    function test_notASentence() {
        for (const q of ["", "photos", "yesterday", "last week", "la semaine dernière", "les pdf", "firefox", "dark mode", "invoice 2024", "facture 2024", "may the force", "mayor of london",
                "what is the weather today", "how many days until june", "combien de jours depuis juin", "12 km in mi", "=12+3", "350 / 12 * 1.2", "3/4", "firmware 2.1", "~/notes d'hier", "volume 40", "notes from 2031", "notes du 31 juin",
                "one two three four five six seven eight nine words from yesterday", "x".repeat(300) + " yesterday"])
            compare(asks(q), "", q);
        verify(!read("video editor").sure, "it may be an app: shown only when a file matches or nothing else does");
        verify(!read("les photos de Léa").sure);
        compare(asks("devis cuisine avril"), "devis cuisine | kind is-not folder, modified after 2026-03-31, modified before 2026-05-01", "of that month, or a name that says so");
        verify(!read("devis cuisine avril").sure);
        for (const q of ["restart the computer tonight", "turn on do not disturb until Monday", "météo Lyon ce week-end", "appeler le dentiste lundi"])
            verify(!read(q).sure, q);
        for (const q of ["notes d'hier", "yesterday's notes", "le fichier qui dit bonjour", "photos yesterday", "notes since monday", "report changed today", "notes du 3 au 14 août"])
            verify(read(q).sure, q);
    }

    function test_location() {
        const f = read("la note 50% & co qui parle d'assurance à 100: d'hier");
        const url = Find.location(f);
        compare(url, "grassfield-search:/?q=note%2050%25%20%26%20co&c=contents%3Acontains%3A%3Aassurance%20%C3%A0%20100&c=kind%3Ais-not%3A%3Afolder&c=modified%3Ayesterday%3A%3A");
    }

    readonly property var words: ({holds: "contains “%1”", kinds: {pdf: "PDF"}, modified: "Modified %1", opened: "Opened %1", created: "Created %1", today: "today", yesterday: "yesterday", thisWeek: "this week",
            thisMonth: "this month", thisYear: "this year", lastWeek: "last week", lastMonth: "last month", lastYear: "last year", day: "on %1", "in": "in %1", since: "since %1", before: "before %1", after: "after %1",
            range: "from %1 to %2"})

    function described(query) {
        const f = read(query);
        return Find.describe(f, words, d => d.getDate() + "/" + (d.getMonth() + 1), d => (d.getMonth() + 1) + "/" + d.getFullYear());
    }

    function test_describe() {
        compare(described("the quote of last week"), "quote · Modified last week");
        compare(described("pdf opened yesterday that say hello"), "contains “hello” · PDF · Opened yesterday");
        compare(described("notes from June 2025"), "notes · Modified in 6/2025");
        compare(described("notes from 2024"), "notes · Modified in 2024");
        compare(described("notes of the 12th of June"), "notes · Modified on 12/6");
        compare(described("notes from two weeks ago"), "notes · Modified from 7/12 to 13/12");
        compare(described("notes of the last 3 days"), "notes · Modified since 23/12");
        compare(described("notes since June"), "notes · Modified since 1/6");
        compare(described("notes before 2025"), "notes · Modified before 1/1");
        compare(described("notes after June 12"), "notes · Modified after 12/6");
    }

    function test_lines() {
        compare(Find.line('{"path":"/home/a/x.txt","when":12}'), {path: "/home/a/x.txt", when: 12});
        compare(Find.line('{"done":true,"lacks":["items",3]}'), {lacks: ["items"]});
        for (const bad of ["", "x", "null", "3", "[]", '{"path":"x.txt"}', '{"path":3}', "{}"])
            compare(Find.line(bad), null, bad);
    }

    function test_order() {
        const files = [{path: "/h/a/old.jpg", when: 1}, {path: "/h/node_modules/x/new.jpg", when: 9}, {path: "/h/b/new.jpg", when: 5}];
        compare(Find.order(files, read("photos d'hier"), {home: "/h"}, 20), ["/h/b/new.jpg", "/h/a/old.jpg", "/h/node_modules/x/new.jpg"]);
        compare(Find.order(files, read("photos d'hier"), {home: "/h"}, 1), ["/h/b/new.jpg"]);
        compare(Find.order([{path: "/h/Le devis Lilas.pdf", when: 9}, {path: "/h/devis.pdf", when: 1}], read("devis d'hier"), {home: "/h"}, 20), ["/h/devis.pdf", "/h/Le devis Lilas.pdf"]);
    }
}
