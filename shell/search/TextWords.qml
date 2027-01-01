pragma Singleton
import QtQuick

// The names of the text commands and of the languages of Translate (TextCommands.js), for Search and for José.
QtObject {
    id: root

    // A language, as it stands in "Translate to Spanish".
    function languageName(code: string): string {
        const names = {
            en: qsTr("English", "in: Translate to English"),
            fr: qsTr("French", "in: Translate to French"),
            es: qsTr("Spanish", "in: Translate to Spanish"),
            de: qsTr("German", "in: Translate to German"),
            it: qsTr("Italian", "in: Translate to Italian"),
            pt: qsTr("Portuguese", "in: Translate to Portuguese"),
            nl: qsTr("Dutch", "in: Translate to Dutch"),
            pl: qsTr("Polish", "in: Translate to Polish"),
            sv: qsTr("Swedish", "in: Translate to Swedish"),
            tr: qsTr("Turkish", "in: Translate to Turkish"),
            ru: qsTr("Russian", "in: Translate to Russian"),
            uk: qsTr("Ukrainian", "in: Translate to Ukrainian"),
            ar: qsTr("Arabic", "in: Translate to Arabic"),
            hi: qsTr("Hindi", "in: Translate to Hindi"),
            zh: qsTr("Chinese", "in: Translate to Chinese"),
            ja: qsTr("Japanese", "in: Translate to Japanese"),
            ko: qsTr("Korean", "in: Translate to Korean")
        };
        return names[code] ?? "";
    }

    // What is done to the text, on its button and above its answer.
    function title(what: string, to: string): string {
        return ({summarize: qsTr("Summarize"), improve: qsTr("Improve"), correct: qsTr("Correct", "a button: corrects the mistakes of a text"), soften: qsTr("Softer", "a button: says a text in a warmer and more polite way"), translate: qsTr("Translate to %1", "a language").arg(root.languageName(to)), explain: qsTr("Explain")})[what];
    }
}
