pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import Quickshell
import qs.jose
import qs.notifications
import qs.services

// Answers with amounts, a table, minutes and passages, in her REAL panel (tests/shell/jose_drawn.sh). Prints "jose-drawn: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0
    readonly property string shots: Quickshell.env("JOSE_SHOTS")
    property int at: 0
    readonly property bool french: Quickshell.env("GRASSFIELD_LANG") === "fr"

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function after(ms: int, then: var): void {
        const from = Date.now();
        when(ms + " ms", () => Date.now() - from >= ms, then);
    }

    function finish(): void {
        console.log(failures.length === 0 ? "jose-drawn: PASS" : "jose-drawn: FAIL " + failures.join("; "));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    Timer {
        interval: 10
        repeat: true
        running: true
        onTriggered: {
            const u = root.until ?? {cond: () => false};
            if (++root.ticks > 800) {
                root.until = null;
                root.check("waited in vain for " + root.waited, false);
                root.finish();
            } else if (u.cond()) {
                root.until = null;
                try {
                    u.then();
                } catch (e) {
                    root.check(root.waited + ": " + e, false);
                    root.finish();
                }
            }
        }
    }

    Binding {
        target: Appearance
        property: "dark"
        value: Settings.dark
    }
    Binding {
        target: Appearance
        property: "reduceTransparency"
        value: Settings.reduceTransparency
    }
    Binding {
        target: Appearance
        property: "reduceMotion"
        value: Settings.reduceMotion
    }
    Binding {
        target: Appearance
        property: "increaseContrast"
        value: Settings.increaseContrast
    }
    Binding {
        target: Appearance
        property: "textScale"
        value: Settings.textSize
    }

    FloatingWindow {
        implicitWidth: 800
        implicitHeight: 768

        Rectangle {
            id: stage
            width: Tokens.josePanelWidth + 2 * Tokens.spacingLg
            height: (panel.item as Item)?.height + 2 * Tokens.spacingLg
            color: Appearance.dark ? Tokens.colorBrand.slate : Tokens.colorBrand.sage

            Loader {
                id: panel
                x: Tokens.spacingLg
                y: Tokens.spacingLg
                active: Jose.open
                sourceComponent: JosePanel {}
            }
        }

        TestCase {
            id: typist
            when: false
        }
    }

    // In the last answer.
    function named(name: string): var {
        const last = found("joseText", panel.item);
        return name === "joseText" ? last : found(name, last);
    }
    function found(name: string, from: var): var {
        const items = from !== null ? [from] : [];
        while (items.length > 0) {
            const item = items.pop();
            if (item.objectName === name && item.visible)
                return item;
            for (const c of item.children)
                items.push(c);
        }
        return null;
    }

    // A picture, then what comes after.
    function shoot(name: string, then: var): void {
        if (shots === "") {
            then();
            return;
        }
        let done = false;
        after(Tokens.motionSlow, () => {
            stage.grabToImage(result => {
                result.saveToFile(shots + "/" + at++ + "-" + name + ".png");
                done = true;
            }, Qt.size(stage.width * 2, stage.height * 2));
            when("the picture", () => done, then);
        });
    }

    // An answer as a model gives it: it comes, then it is whole.
    function answer(asked: string, text: string, more: var): void {
        Jose.begin(Object.assign(Jose.exchange(asked, false), more ?? {}));
        Jose.patch({text: text});
        check("nothing is drawn of an answer that is still coming", named("joseFigures") === null && named("joseTimes") === null && named("joseMinutes") === null);
        Jose.patch({state: "done", text: text, message: "", actions: []});
    }

    // Every text in view under an item, in the order they are drawn.
    function texts(item: var): var {
        let out = item.visible && item instanceof Text && item.text !== "" ? [item.text] : [];
        for (const c of item.visible ? item.children : [])
            out = out.concat(texts(c));
        return out;
    }

    Component.onCompleted: when("the settings", () => Settings.loaded, bill)

    function bill(): void {
        Jose.show();
        if (french)
            answer("v\u00e9rifie l'addition de ce ticket", "L'addition du ticket\n\n- Pagne wax (6 yards) : 13 500 FCFA\n- Fil et boutons : 2 000 FCFA\n- Doublure : 4 500 FCFA\n- Total : 20 000 FCFA\n\nLe ticket est du 28 d\u00e9cembre.");
        else
            answer("check this receipt", "The receipt\n\n- Wax cotton (6 yards): 13 500 FCFA\n- Thread and buttons: 2 000 FCFA\n- Lining: 4 500 FCFA\n- Total: 20 000 FCFA\n\nIt is of December 28.");
        const card = named("joseFigures");
        check("a bill: " + JSON.stringify(card && texts(card)), card !== null && JSON.stringify(texts(card)) === JSON.stringify(["Wax cotton", "6 yards", "13 500 FCFA", "Thread and buttons", "2 000 FCFA", "Lining", "4 500 FCFA", "Total", "20 000 FCFA", "The total is right."]));
        check("with its heading and what comes after", named("joseLead").text === "The receipt" && texts(named("joseText")).includes("It is of December 28."));
        after(Tokens.motionSlow, () => shoot("bill", wrong));
    }

    function wrong(): void {
        answer("add up", "| Course | Price (EUR) |\n|---|---:|\n| Tea | 4.50 |\n| Cake | 3.25 |\n| Total | 8.00 |");
        check("a total that is not theirs is said: " + JSON.stringify(texts(named("joseFigures"))), texts(named("joseFigures")).includes("The lines add up to 7.75\u00a0EUR."));
        answer("compare", french ? "Le devis B est le moins cher\n\n- Devis A (pose comprise) : 412 000 FCFA\n- Devis B (sans le panneau) : 265 000 FCFA\n- Devis C : 398 000 FCFA\n\nDemandez \u00e0 B le prix du panneau avant de choisir."
            : "Quote B is the cheapest\n\n- Quote A (fitting included): 412 000 FCFA\n- Quote B (without the panel): 265 000 FCFA\n- Quote C: 398 000 FCFA\n\nAsk B for the price of the panel before you choose.");
        check("quotes are compared, nothing is added up", named("joseFigures") !== null && named("joseFigures").sum === "");
        after(Tokens.motionSlow, () => shoot("compared", () => {
            answer("the week", french ? "Votre semaine\n\n| Jour | Matin | Soir |\n|---|---|---|\n| Lundi | March\u00e9 | |\n| Mardi | Atelier | Chorale |" : "Your week\n\n| Day | Morning | Evening |\n|---|---|---|\n| Monday | Market | |\n| Tuesday | Workshop | Choir |");
            const seen = texts(named("joseText"));
            check("a table is rows: " + JSON.stringify(seen), seen.includes("Monday") && seen.includes("Morning: Workshop, Evening: Choir") && !seen.some(t => t.includes("|")));
            after(Tokens.motionSlow, () => shoot("table", kept));
        }));
    }

    // A text that was written again is read as it will be written.
    function kept(): void {
        const text = "Prices\n\n- Tea: 4 EUR\n- Cake: 3 EUR";
        answer("correct", text, {alone: true});
        check("a text command stays a text", named("joseFigures") === null);
        answer("combien de temps pour un \u0153uf", french ? "Comptez \u00e0 partir du moment o\u00f9 l'eau fr\u00e9mit\n\n- \u00c0 la coque : 3 minutes\n- Mollet : 6 minutes\n- Dur : 10 minutes\n\nPlongez-les dans l'eau froide d\u00e8s la fin : la coquille se d\u00e9tache mieux."
            : "Count from the simmer\n\n- Runny: 3 minutes\n- Soft: 6 minutes\n- Hard: 10 minutes\n\nPut them in cold water at once: the shell comes off better.");
        check("minutes as large as a clock's: " + JSON.stringify(named("joseTimes") && texts(named("joseTimes"))), named("joseTimes") !== null && named("joseMinutes") === null);
        named("joseTime1").clicked();
        check("a press that was on its way starts nothing", Countdowns.items.length === 0);
        after(Tokens.panelAlertArmMs + 50, () => shoot("times", count));
    }

    function count(): void {
        Jose.draft = "and then";
        named("joseTime1").clicked();
        check("its timer: " + JSON.stringify(Countdowns.items), Countdowns.items.length === 1 && Countdowns.items[0].label === (french ? "Mollet" : "Soft") && Math.abs(Countdowns.items[0].ends - Date.now() - 360000) < 2000);
        check("what is typed stays: " + Jose.last.asked, Jose.draft === "and then" && Jose.last.known && Jose.last.asked === "Timer: 6 min, Soft" && Jose.last.actions.some(a => a.id === "undo"));
        Jose.draft = "";
        after(Tokens.panelAlertArmMs + 50, () => shoot("counted", () => {
            Jose.run("undo");
            check("and is undone", Countdowns.items.length === 0);
            answer("how long does green tea steep", "Two to three minutes in water at 75 degrees, 5 minutes at most.");
            check("a wait in a sentence is a button: " + named("joseMinutes")?.text, named("joseMinutes")?.text === "Start a Timer: 5 min");
            answer("how long is the drive", "- By the coast: 50 minutes\n- By the hills: 70 minutes");
            check("a journey is no timer", named("joseMinutes") === null && named("joseTimes") === null);
            after(Tokens.panelAlertArmMs + 50, cited);
        }));
    }

    // A passage opens its document where it stands.
    function cited(): void {
        const quotes = french ? [{head: "2 \u00b7 page 3", text: "Article 7. Le d\u00e9p\u00f4t est rendu dans les deux mois qui suivent la remise des cl\u00e9s.", page: 3, line: 0}, {head: "4 \u00b7 page 5", text: "Un \u00e9tat des lieux est fait \u00e0 la sortie.", page: 5, line: 0}]
            : [{head: "2 \u00b7 page 3", text: "Article 7. The deposit is given back in the two months after the keys.", page: 3, line: 0}, {head: "4 \u00b7 page 5", text: "The rooms are looked at together on the last day.", page: 5, line: 0}];
        answer("the deposit", french ? "Deux mois apr\u00e8s la remise des cl\u00e9s" : "Two months after the keys are given back", {given: {name: "lease.pdf", words: 900, text: "", path: Quickshell.env("JOSE_FILE")}});
        Jose.patch({quotesTitle: french ? "Passages cit\u00e9s" : "Passages cited", quotes: quotes});
        const passage = named("joseQuote");
        check("a passage can be pressed", passage !== null && passage.opens);
        after(Tokens.motionSlow, () => shoot("passages", () => {
            passage.clicked();
            check("her panel makes room", !Jose.open);
            after(Tokens.motionSlow, finish);
        }));
    }
}
