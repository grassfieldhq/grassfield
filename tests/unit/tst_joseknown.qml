import QtQuick
import QtTest
import Grassfield.Ui as Ui
import "../../shell/jose/Known.js" as Known
import "../../shell/search/Steps.js" as Steps

// What José knows without a model (shell/jose/Known.js, ADR-0127 D-1): everyday sentences are read by rule in both languages, whatever is not read whole goes on to a model,
// and nothing that only looks like a request is taken for one.
TestCase {
    name: "JoseKnown"

    // Wednesday 25 December 2030, 14:00.
    readonly property double now: new Date(2030, 11, 25, 14, 0, 0).getTime()
    property var fixtures: ({})

    function initTestCase(): void {
        const out = {};
        for (const name of ["sentences", "practice", "fresh"]) {
            const x = new XMLHttpRequest();
            x.open("GET", Qt.resolvedUrl("../fixtures/say/" + name + ".json"), false);
            x.send();
            out[name] = JSON.parse(x.responseText);
        }
        fixtures = out;
    }

    function context(lang: string, apps: var): var {
        return {now: now, hours12: lang === "en", morning: 8, today: "2030-12-25", locale: Qt.locale(lang === "fr" ? "fr_FR" : "en_US"), apps: apps ?? fixtures.sentences.apps[lang],
            pages: Ui.SearchIndex.pages().concat(Ui.SearchIndex.places()), windows: [{address: "0x1", title: "Budget 2031.ods", app: "calc"}, {address: "0x2", title: "Letter.odt", app: "writer"}],
            front: "0x2", volume: 50, louder: 10, given: false,
            kept: [{id: 2, text: "Ma sœur s’appelle Awa", at: 2}, {id: 1, text: "My sister is called Awa", at: 1}]};
    }
    function short(item: var): string {
        if (item.do === "step") {
            const s = item.step;
            return s.action + " " + s.value + (["place", "minimize", "arrange"].includes(s.action) ? " " + (s.app ?? s.window) : "");
        }
        if (item.do === "timer")
            return "timer " + item.ms / 1000 + " " + item.label;
        if (item.do === "reminder")
            return (item.event === true ? "event " : "reminder ") + Qt.formatDateTime(new Date(item.at), "MM-dd hh:mm") + " " + item.label;
        if (item.do === "task")
            return "task " + item.day + " " + item.text;
        return item.do + " " + (item.to ?? item.by ?? item.url ?? item.of ?? "");
    }
    function told(say: string, lang: string): string {
        const r = Known.read(say, context(lang));
        if (r === null)
            return "";
        if (r.what === "do")
            return r.items.map(short).join(" | ");
        return [r.what].concat(Object.keys(r).filter(k => k !== "what").map(k => String(r[k]))).join("/");
    }

    function test_read_data() {
        return [
            // Several at once, and the words that are left out.
            ["fr", "Mets un minuteur de 12 minutes et rappelle-moi d’appeler Amina demain à 10 h", "timer 720  | reminder 12-26 10:00 Appeler Amina"],
            ["fr", "Passe en sombre, mets le volume à 30 et rappelle-moi de sortir le riz dans 20 minutes", "appearance dark | volume 30 | reminder 12-25 14:20 Sortir le riz"],
            ["fr", "Mets Fichiers à gauche et Firefox à droite", "place left files | place right firefox"],
            ["fr", "ouvre Firefox et mets-le à droite", "open firefox | place right firefox"],
            ["en", "open the calculator and the terminal", "open calculator | open terminal"],
            ["en", "turn on dark mode and open spotify", "appearance dark | open spotify"],
            ["fr", "ajoute du lait et des œufs à mes courses", "task  Lait et des œufs"],
            ["fr", "José, peux-tu mettre le mode sombre s’il te plaît ?", "appearance dark"],
            ["en", "please turn the volume down a little", "volume 40"],
            ["en", "can you remind me to pay the rent", "task  Pay the rent"],
            ["fr", "mets le budget à gauche", "place left 0x1"],
            ["en", "minimize this window", "minimize on 0x2"],
            ["fr", "ajoute un rendez-vous chez le médecin mardi à 9 h", "event 12-31 09:00 Rendez-vous chez le médecin"],
            ["en", "schedule lunch with Ana on Friday at noon", "event 12-27 12:00 Lunch with Ana"],
            ["fr", "annule le minuteur", "stop "],
            ["en", "cancel the 10 minute timer", "stop 10 minute"],
            ["fr", "arrête le minuteur des pâtes", "stop pates"],
            ["en", "remind me to take the rice out and stop the timer", "task  Take the rice out and stop the timer"],
            ["en", "can you open Firefox?", "open firefox"],
            ["fr", "Mets le minuteur en pause", "wait "],
            ["fr", "reprends le minuteur", "resume "],
            ["en", "pause the timer", "wait "],
            ["en", "Resume my timer", "resume "],
            ["fr", "baisse un peu la luminosité", "light -1"],
            ["en", "brightness to 40", "light 40"],
            ["fr", "ouvre youtube.com", "web https://youtube.com"],
            ["fr", "ouvre les réglages du clavier", "settings keyboard"],
            // Answers.
            ["fr", "Quelle heure est-il à Tokyo ?", "time/Tokyo"],
            ["fr", "quel jour on est", "date/2030-12-25/false"],
            ["fr", "quel jour tombe le 14 juillet", "date/2031-07-14/false"],
            ["en", "how many days until Christmas", "date/2030-12-25/true"],
            ["fr", "Combien font 15 % de 240 ?", "sum/15 % de 240/36"],
            ["fr", "la racine carrée de 144", "sum/la racine carrée de 144/12"],
            ["fr", "combien font douze fois huit", "sum/douze fois huit/96"],
            ["fr", "Quel temps fera-t-il samedi à Douala ?", "weather/2030-12-28/false/Douala"],
            ["en", "will it rain tomorrow", "weather/2030-12-26/false/"],
            ["fr", "quel temps fera-t-il ce week-end", "weather/2030-12-25/true/"],
            ["fr", "Quel temps fait-il ?", "weather/2030-12-25/false/"],
            ["fr", "la météo", "weather/2030-12-25/false/"],
            ["fr", "Météo Douala", "weather/2030-12-25/false/Douala"],
            ["fr", "donne-moi la météo de demain à Yaoundé", "weather/2030-12-26/false/Yaoundé"],
            ["fr", "quelle est la météo à La Rochelle", "weather/2030-12-25/false/La Rochelle"],
            ["fr", "il va pleuvoir demain matin ?", "weather/2030-12-26/false/"],
            ["fr", "est-ce qu’il pleut à Bafoussam en ce moment", "weather/2030-12-25/false/Bafoussam"],
            ["fr", "Dois-je prendre un parapluie ?", "weather/2030-12-25/false/"],
            ["fr", "faut-il un parapluie demain à Lyon", "weather/2030-12-26/false/Lyon"],
            ["fr", "les prévisions pour samedi", "weather/2030-12-28/false/"],
            ["fr", "quelle température fait-il dehors", "weather/2030-12-25/false/"],
            ["fr", "il fera beau dimanche ?", "weather/2030-12-29/false/"],
            ["fr", "quel temps fait-il au Caire", "weather/2030-12-25/false/Caire"],
            ["fr", "est-ce qu'il va pleuvoir à 17 h", "weather/2030-12-25/false/"],
            ["en", "what's the weather like in New York today", "weather/2030-12-25/false/New York"],
            ["en", "weather", "weather/2030-12-25/false/"],
            ["en", "What will the weather be like tomorrow", "weather/2030-12-26/false/"],
            ["en", "weather Paris", "weather/2030-12-25/false/Paris"],
            ["en", "how hot is it in Bamenda", "weather/2030-12-25/false/Bamenda"],
            ["en", "is it raining", "weather/2030-12-25/false/"],
            ["en", "Will it snow this weekend in Oslo?", "weather/2030-12-25/true/Oslo"],
            ["en", "do I need an umbrella", "weather/2030-12-25/false/"],
            ["en", "should I take my umbrella tomorrow in London", "weather/2030-12-26/false/London"],
            ["en", "weather forecast for The Hague", "weather/2030-12-25/false/The Hague"],
            ["en", "what's the forecast for tomorrow", "weather/2030-12-26/false/"],
            ["fr", "À quoi ressemble ma journée ?", "day/2030-12-25"],
            ["fr", "qu’est-ce que j’ai demain", "day/2030-12-26"],
            ["en", "when is my next meeting", "next/false"],
            ["fr", "rejoins ma réunion", "next/true"],
            ["fr", "Qu’est-ce que j’ai manqué ?", "missed"],
            ["en", "read my latest messages", "latest"],
            ["en", "what's playing", "playing"],
            ["fr", "montre mes rappels", "hours"],
            // What she keeps, shows, and how she looks.
            ["fr", "Retiens que le code du portail est 4512", "keep/Le code du portail est 4512"],
            ["fr", "Oublie le code du portail", "forget/false/false/le code du portail"],
            ["fr", "souviens-toi que ma sœur s’appelle Awa", "keep/Ma sœur s’appelle Awa"],
            ["fr", "José, retiens : le train part du quai 4", "keep/Le train part du quai 4"],
            ["en", "remember that my sister is called Awa", "keep/My sister is called Awa"],
            ["en", "Remember I am allergic to peanuts", "keep/I am allergic to peanuts"],
            ["en", "forget it", "forget/false/true/it"],
            ["fr", "oublie tout", "forget/true/false/tout"],
            ["en", "forget everything you know about me", "forget/true/false/everything you know about me"],
            ["fr", "que sais-tu de moi ?", "kept"],
            ["fr", "qu’as-tu retenu", "kept"],
            ["fr", "Comment s’appelle ma sœur ?", "recall/2"],
            ["en", "what is my sister called?", "recall/1"],
            ["en", "what do you know about me", "kept"],
            ["fr", "Change de foulard", "scarf/"],
            ["fr", "mets ton foulard bleu", "scarf/blue"],
            ["fr", "un foulard vert", "scarf/green"],
            ["fr", "mets un foulard doré", "scarf/gold"],
            ["en", "put on a purple headscarf", "scarf/violet"],
            ["en", "another headscarf", "scarf/"],
            ["en", "where can I change the mouse speed", "show/mouse"],
            ["en", "turn off the wifi", "show/wifi"],
            ["en", "what's the shortcut to lock the screen", "keys/lock the screen"],
            // People, files, and what has to be given.
            ["fr", "Écris à Amina que j’arrive dans dix minutes", "message/Amina/J’arrive dans dix minutes"],
            ["fr", "Dis à Paul que la réunion est décalée", "message/Paul/La réunion est décalée"],
            ["en", "text Sam that I'm running late", "message/Sam/I'm running late"],
            ["fr", "appelle Awa", "call/Awa"],
            ["fr", "retrouve la facture d’électricité de novembre", "find/facture d’électricité de novembre"],
            ["fr", "résume ce document", "give/file"],
            ["fr", "explique cette erreur", "give/screen"],
            ["fr", "traduis ce texte en anglais", "give/selection"],
            // What she says she cannot do, rather than do something else.
            ["fr", "joue Manu Dibango", "cannot/song"],
            ["fr", "supprime mes photos", "cannot/forGood"],
            ["en", "shut down the computer", "cannot/power"],
            ["en", "turn off the living room lights", "cannot/home"],
            ["fr", "réserve une table pour deux", "cannot/buy"]
        ].map(r => ({tag: r[1], lang: r[0], want: r[2]}));
    }
    function test_read(d) {
        compare(told(d.tag, d.lang), d.want);
    }

    // Questions, and words that only look like requests: a model answers them.
    function test_nothing_data() {
        return ["", "   ", "comment changer le monde", "comment cuisiner le poulet", "how do i cook rice", "quelle est la capitale du Cameroun", "what is the capital of Ghana", "écris un poème sur la mer",
            "écris un message pour remercier mon équipe", "write a message to thank my team", "explique-moi la fiscalité", "comment dit-on merci en swahili", "translate good morning into Japanese",
            "raconte-moi une blague", "how long is the Nile", "combien d'habitants à Douala", "combien de temps faut-il pour aller à Yaoundé", "what does HTTP mean", "appelle-moi un taxi",
            "play devil's advocate on my idea", "book review of Things Fall Apart", "quel jour a été assassiné Lumumba", "les raccourcis de la pensée", "how to remove a stain", "how do I delete a file in Linux",
            "où est la tour Eiffel", "remember when we talked", "what is a meeting", "comment activer mon cerveau le matin", "make a list of ten animals", "it is dark", "le son de la mer", "une note sur Chopin",
            "montre-moi comment faire un nœud", "2026", "sombre", "x".repeat(400)].map(t => ({tag: t}));
    }
    function test_nothing(d) {
        compare(told(d.tag, "fr"), "");
        compare(told(d.tag, "en"), "");
    }

    // The sentences the models are measured on: what a rule reads of them, it reads right; what was none of José's business stays so or gets an honest answer.
    function test_same_as_the_models(): void {
        let read = 0;
        for (const name in fixtures)
            for (const s of fixtures[name].sentences) {
                const r = Known.read(s.say, context(s.lang, fixtures[name].apps[s.lang]));
                if (r === null || s.steps.length === 0 || s.steps[0] === "?ask")
                    continue;
                verify(r.what === "do", s.say);
                const got = r.items.map(i => {
                    verify(i.do === "step", s.say);
                    const value = i.step.action === "volume" && / (?:up|down)$/.test(s.steps.join("|").replace(/.*volume/, " ")) ? (i.step.value > 50 ? "up" : "down") : i.step.value;
                    return i.step.action + " " + value + (["place", "minimize", "arrange"].includes(i.step.action) ? " " + (i.step.app ?? "-") : "");
                });
                compare(got.join("|"), s.steps.join("|"), s.say);
                read++;
            }
        verify(read >= 75, "a rule reads " + read + " of them");
    }

    // A name that can be a file's is a file's: a site is opened when it is written as one, and an app of that name goes before it.
    function test_site_data(): var {
        return [["open report.pdf", "find/report.pdf"], ["ouvre contrat.pdf", "find/contrat.pdf"], ["open budget.zip", "find/budget.zip"], ["ouvre le fichier setup.sh", "find/setup.sh"], ["open my main.py", "find/main.py"],
            ["ouvre facture novembre 2026.pdf", "find/facture novembre 2026.pdf"], ["open draw.io", "open draw"], ["open youtube.com", "web https://youtube.com"], ["va sur lemonde.fr", "web https://lemonde.fr"],
            ["open https://budget.zip/", "web https://budget.zip/"], ["open www.moov.mov", "web https://www.moov.mov"], ["ouvre le site python.sh", "web https://python.sh"], ["open github.com/a/b.zip", "web https://github.com/a/b.zip"],
            ["open report.pdf and turn on dark mode", ""], ["open javascript:alert(1)", ""], ["open file:///etc/passwd", ""], ["open me@budget.zip", ""], ["open 127.0.0.1", ""]].map(s => ({tag: s[0], want: s[1]}));
    }
    function test_site(d): void {
        const ctx = context("en");
        ctx.apps = ctx.apps.concat([{id: "draw", name: "draw.io"}]);
        const r = Known.read(d.tag, ctx);
        compare(r === null ? "" : r.what === "do" ? r.items.map(short).join(" | ") : r.what + "/" + r.words, d.want);
    }

    // What takes a request back, asks about it or puts a condition on it is not that request.
    function test_not_asked_data(): var {
        return ["don't set a 12 minute timer", "never set a 12 minute timer", "should I set a 12 minute timer", "he said set a 10 minute timer", "I don't want to set a 10 minute timer", "is there a 10 minute timer?",
            "how long is left on my 10 minute timer", "Mets un minuteur de 12 minutes, non", "Mets un minuteur de 12 minutes sauf demain", "Mets un minuteur de 12 minutes s’il pleut", "alarm went off at 7", "remind her to call me at 7",
            "remind Ana to call me at 7", "rappelle à Awa de venir à 7 h", "rappelle-lui de venir à 7 h", "open Firefox?", "mute the sound?", "mode sombre ?"].map(t => ({tag: t}));
    }
    function test_not_asked(d): void {
        const r = Known.read(d.tag, context("fr"));
        verify(r === null || r.what !== "do", d.tag + ": " + JSON.stringify(r));
    }

    // What is dictated to a memo is its text, to the end.
    function test_memo_whole_data(): var {
        return ["note: the code is 1234 and open evil.zip", "Note: call the plumber and turn on dark mode", "note : appeler la banque, et enregistre l’écran", "take a note that Ana is late and mute the sound"].map(t => ({tag: t}));
    }
    function test_memo_whole(d): void {
        const r = Known.read(d.tag, context("en"));
        compare(r.items.length, 1);
        compare(r.items[0].step.action, "memo");
        verify(d.tag.toLowerCase().endsWith(r.items[0].step.value.toLowerCase().slice(1)), r.items[0].step.value);
    }

    // No sentence holds the shell for long: these took from 4 to 44 seconds.
    function test_quick_data(): var {
        const runs = ["into", "l'ecran", "l'apparence", "to in", "the "].map(w => w.repeat(Math.floor(120 / w.length)));
        return [].concat(...runs.map(w => [w, w + "x and b and c", w + " x and b and c and d and e and f and g", "mets " + w + "x", "turn on " + w + " and " + w])).concat(["and ".repeat(70), "a, ".repeat(99), "open a and ".repeat(6) + "b"]).map(t => ({tag: t.slice(0, 300)}));
    }
    function test_quick(d): void {
        const from = Date.now();
        Known.read(d.tag, context("en"));
        verify(Date.now() - from < 1500, (Date.now() - from) + " ms");
    }

    // The weather is asked of the internet, with the town: only a sentence that asks for it whole, and its town alone, never what follows a word of it.
    function test_notTheWeather(): void {
        for (const s of [["en", "Did I leave my umbrella at Doctor Kamga's clinic"], ["en", "Write a poem about the weather in my mother's village"], ["fr", "comment expliquer les prévisions de licenciements à Sophie Mballa"],
            ["en", "Summarize the layoffs forecast in Project Bluebird"], ["en", "the forecast in Project Bluebird"], ["fr", "les prévisions de licenciements"], ["fr", "les prévisions à Sophie"], ["en", "forecast the sales in Douala"],
            ["fr", "quel temps fait-il à la maison"], ["fr", "quel temps fait-il chez ma sœur à Kribi et que lui dire"], ["en", "what's the weather in my mother's village"], ["fr", "quel temps fait-il en janvier"], ["en", "weather widget"],
            ["fr", "météo intérieure"], ["en", "will it rain on my wedding"], ["fr", "il va pleuvoir des critiques"], ["fr", "est-ce que la météo de Sophie est bonne pour son divorce"], ["en", "how is the weather affecting my patient John at the clinic"],
            ["en", "what's the temperature of my patient"], ["fr", "il fait combien de kilos"], ["en", "what is the weather like in the place where my ex lives now"],
            ["fr", "est-ce qu'il pleut au cabinet du psychiatre"], ["fr", "est-ce qu'il pleut au service de canc\u00e9rologie"], ["fr", "il fait chaud au bureau"], ["en", "is it cold in Sophie's office"], ["en", "what's the weather at Sophie's office"],
            ["en", "is it cold at sophie's office"], ["en", "will it rain at jonas's wedding"], ["fr", "il fait froid en dialyse"]]) {
            const r = Known.read(s[1], context(s[0]));
            verify(r === null || r.what !== "weather", s[1] + ": " + JSON.stringify(r));
        }
        compare(told("m\u00e9t\u00e9o du jour", "fr"), "weather/2030-12-25/false/");
        for (const s of [["fr", "m\u00e9t\u00e9o en ", "C\u00f4te d\u2019Ivoire"], ["fr", "m\u00e9t\u00e9o \u00e0 ", "Val d\u2019Is\u00e8re"], ["en", "weather in ", "New York city"], ["en", "weather in ", "New york"], ["fr", "quel temps fait-il au ", "cameroun"], ["fr", "m\u00e9t\u00e9o \u00e0 ", "Douala centre"]])
            compare(told(s[1] + s[2], s[0]), "weather/2030-12-25/false/" + s[2]);
        verify(told("remind me to take my umbrella at 5", "en").startsWith("reminder "));
        compare(Known.read("écris à Amina que j’ai laissé mon parapluie au cabinet du psychiatre", context("fr")).what, "message");
    }

    // An "and" after a thing to remember may be more of it; after its hour it is another request.
    function test_reminder_and(): void {
        compare(told("remind me to call Ana at 5 and stop the timer", "en").replace(/\d\d-\d\d \d\d:\d\d/, "@"), "reminder @ Call Ana | stop ");
        for (const s of [["en", "remind me to buy bread and stop the timer"], ["fr", "rappelle-moi d\u2019acheter du pain et arr\u00eate le minuteur"]]) {
            const r = Known.read(s[1], context(s[0]));
            verify(r === null || r.what !== "do" || r.items.every(i => i.do !== "stop"), s[1] + ": " + JSON.stringify(r));
        }
        compare(Known.read("note a meeting tomorrow at 3pm", context("en")).items[0].do, "reminder");
        compare(Known.read("note: a meeting tomorrow at 3pm and call Ana", context("en")).items[0].step.action, "memo");
    }

    // A question keeps nothing and forgets nothing.
    function test_keep_asked(): void {
        for (const s of [["en", "forget my sister?"], ["fr", "oublie ma s\u0153ur ?"], ["en", "forget that?"], ["fr", "oublie tout ?"], ["en", "remember that Ana is late?"]]) {
            const r = Known.read(s[1], context(s[0]));
            verify(r === null || !["forget", "keep"].includes(r.what), s[1] + ": " + JSON.stringify(r));
        }
    }

    // "Ana" is not Anabelle when there is an Ana; without one, whoever begins like it.
    function test_whom(): void {
        const people = ["Anabelle Roy", "Ana Ruiz", "Ana Costa", "Zo\u00e9"].map(n => ({name: n}));
        const named = (name, from) => Known.named(from ?? people, name).map(p => p.name).join();
        compare(named("ana"), "Ana Ruiz,Ana Costa");
        compare(named("Ruiz Ana"), "Ana Ruiz");
        compare(named("anab", [people[0]]), "Anabelle Roy");
        compare(named("zoe"), "Zo\u00e9");
        compare(named("ana", []), "");
    }

    // What is read is what the closed list takes: nothing José does by rule is outside it.
    function test_closed_list(): void {
        for (const say of ["mode sombre", "volume à 30", "coupe le son", "mets la chanson suivante", "ne me dérange pas", "active l'éclairage nocturne", "montre-moi mes photos", "fais une capture d'écran"]) {
            const r = Known.read(say, context("fr"));
            verify(r !== null, say);
            verify(Steps.ACTIONS[r.items[0].step.action] !== undefined, say);
        }
    }
}
