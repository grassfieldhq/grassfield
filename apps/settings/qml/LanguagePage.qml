pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "General.js" as General

// General > Language & Region (docs/audits/settings-parity-2026-10-26.md § Language
// & Region). The language is Omarchy's (owner decision 2026-10-26): `omarchy-language list` and `omarchy-language` read it,
// `omarchy-language <code>` changes it for the next login (it generates the locale through Omarchy's own grant or pkexec).
// Only in a real session and only when it is installed (Omarchy 4.0.4 has none): otherwise the row shows the session's
// language, and the group says that changing it needs a newer Omarchy (General.languageNote). Omarchy's languages are fifty, Grassfield's
// own those of its catalogues (Backend.interfaceLanguages): they come first in the list, and the group says what happens with another.
// The formats are Grassfield's keys (region.formats, region.firstDayOfWeek): the shell formats its dates, times and numbers
// with them at once (Translator.formats). Not built (docs/specs/settings.md): more than one preferred language, calendars
// other than the Gregorian one, temperature and measurement units (the Weather widget, ADR-0045 OC-14, takes °F or °C from
// the formats' locale), per-app languages.
SettingsPage {
    id: root

    required property var backend
    required property var system
    required property var store

    // Log Out… once a language was changed: Main asks first, then ends the session as the system menu does.
    signal logOutRequested()

    title: qsTr("Language & Region")

    property var languages: []
    property bool listAnswered: false
    property string language: ""
    readonly property bool installed: root.backend.omarchyLanguage === true
    readonly property string note: General.languageNote(root.installed, root.system.dev, root.listAnswered, root.languages.length)
    // The language of Settings' words ("fr_FR": main.cpp). The default locale may be another region's (region.formats).
    readonly property string uiLanguage: Qt.uiLanguage !== "" ? Qt.uiLanguage : Qt.locale().name
    // The session's language (its LANG).
    readonly property string sessionLanguage: General.languageName(Qt.locale(root.uiLanguage).nativeLanguageName, root.uiLanguage)
    // The language sent to omarchy-language until it answered, then the one to log in again for. Whether it still runs is the
    // Backend's (a visit while it runs shows it and cannot start a second one).
    property string pending: ""
    readonly property bool waiting: (root.backend.pendingActions ?? {})["language.act"] !== undefined
    property string changed: ""
    property real now: Date.now()

    readonly property var regions: root.backend ? root.backend.regionLocales() : []
    readonly property string formats: root.store.value("region.formats")
    // The formats the shell uses (General.formatsLocale, the Translator's rule): the language in the chosen region, else the
    // language's own.
    readonly property var formatsLocale: General.formatsLocale(root.uiLanguage, root.formats)
    // A fixed sample, so the formats compare: 19 August of this year, 1 234 567.89.
    readonly property date sample: new Date(new Date(root.now).getFullYear(), 7, 19)

    // The languages Grassfield itself speaks ("en", "fr"), and the names of the list's languages in the interface's language: Omarchy's
    // English ones in English.
    readonly property var spoken: typeof root.backend.interfaceLanguages === "function" ? root.backend.interfaceLanguages() : ["en"]
    readonly property var localNames: {
        const english = root.languages.map(l => l.english);
        return root.uiLanguage.indexOf("en") === 0 || typeof root.backend.languageNames !== "function" ? english
            : General.writingNamed(root.backend.languageNames(english), root.languages, qsTr("simplified %1", "Chinese, by its writing"), qsTr("traditional %1", "Chinese, by its writing"));
    }
    // "English and French".
    readonly property string spokenText: Qt.locale(root.uiLanguage).createSeparatedList(root.languages.map((l, i) => ({l: l, name: root.localNames[i] || l.name}))
        .filter(x => root.spoken.indexOf(x.l.code) >= 0).map(x => x.name))
    readonly property bool changedIsSpoken: General.languageSpoken(root.changed, root.spoken)

    function nameOf(code: string): string {
        for (const l of root.languages) {
            if (l.code === code)
                return l.name;
        }
        return code;
    }

    function setLanguage(code: string): void {
        if (code === root.language)
            return;
        root.changed = "";
        if (root.system.act("language", General.languageArgv(code), "language.act"))
            root.pending = code;
    }

    // Choosing the language's own region stores "auto" (the formats then follow a later language change).
    function setRegion(name: string): void {
        root.store.set("region.formats", name === root.uiLanguage ? "auto" : name);
    }

    Component.onCompleted: {
        if (!root.installed || root.system.dev)
            return;
        root.system.query(["omarchy-language", "list"], "language.list");
        root.system.query(["omarchy-language"], "language.current");
    }

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "language.list") {
                root.languages = ok ? General.parseLanguages(output) : [];
                root.listAnswered = true;
            } else if (tag === "language.current") {
                root.language = ok ? General.currentLanguage(output) : "";
            } else if (tag === "language.act") {
                if (ok)
                    root.changed = root.pending;
                root.pending = "";
                root.system.query(["omarchy-language"], "language.current");
            }
        }
    }

    // The preview's time runs.
    Timer {
        interval: 1000
        repeat: true
        running: root.visible
        onTriggered: root.now = Date.now()
    }

    SettingsGroup {
        caption: qsTr("Preferred Languages")
        footnote: root.note === "tool" ? qsTr("Changing the language needs a newer version of Omarchy.")
            : root.note === "list" ? qsTr("Omarchy did not give its list of languages.")
            : root.system.errors["language.act"] !== undefined ? qsTr("The language could not be changed: %1.").arg(root.system.errors["language.act"])
            : root.changed !== "" && !root.changedIsSpoken ? qsTr("Log out and back in: your other apps will be in %1. Grassfield is not translated into it yet and will be in English.").arg(root.nameOf(root.changed))
            : root.changed !== "" ? qsTr("Log out and back in to use %1 everywhere.").arg(root.nameOf(root.changed))
            : root.spokenText !== "" ? qsTr("Grassfield speaks %1. With another language, your other apps follow it and Grassfield is in English.").arg(root.spokenText) : ""

        SettingsRow {
            place: "primary"
            title: qsTr("Primary language")
            subtitle: root.waiting ? qsTr("Changing the language…") : ""
            valueText: root.languages.length === 0 ? root.sessionLanguage : ""

            ComboBox {
                visible: root.languages.length > 0
                inline: true
                enabled: !root.waiting
                accessibleName: qsTr("Primary language")
                // The native name, and the interface's own name for it beside it; Grassfield's languages first.
                model: General.languageChoices(root.languages, root.spoken, root.localNames, qsTr("%1 — %2"))
                value: root.waiting && root.pending !== "" ? root.pending : root.language
                onPicked: id => root.setLanguage(id)
            }
        }

        SettingsRow {
            objectName: "languageLogOut"
            visible: root.changed !== "" && root.system.errors["language.act"] === undefined
            title: qsTr("The new language needs a new session")

            Button {
                anchors.verticalCenter: parent.verticalCenter
                push: true
                text: qsTr("Log Out…")
                onClicked: root.logOutRequested()
            }
        }

        // The installed apps that speak another language because their translation is a package of its own (the Store adds it).
        TranslationsRow {
            backend: root.backend
            system: root.system
        }
    }

    SettingsGroup {
        // The formats as they read now (the long date and time, then the short one, an amount and a number).
        // A long date wraps inside the row's insets, whole, and the row grows by its lines (audit 2, A8-09: it touched both edges and was cut).
        Item {
            id: formats
            width: parent.width
            readonly property real lineGap: Math.max(Tokens.settingsPreviewLineGap, Tokens.typographyBodyLineHeight)
            readonly property real secondBaseline: Tokens.settingsPreviewFirstBaseline + (first.lineCount - 1) * Tokens.typographyBodyLineHeight + formats.lineGap
            height: Tokens.settingsPreviewRowHeight + formats.secondBaseline - Tokens.settingsPreviewFirstBaseline - Tokens.settingsPreviewLineGap
            Accessible.role: Accessible.StaticText
            Accessible.name: first.text + ". " + second.text

            Text {
                id: first
                textFormat: Text.PlainText
                x: Tokens.settingsRowInset
                y: Tokens.settingsPreviewFirstBaseline - baselineOffset
                width: parent.width - 2 * Tokens.settingsRowInset
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                text: qsTr("%1 at %2").arg(root.formatsLocale.toString(new Date(root.now), root.formatsLocale.dateFormat(Locale.LongFormat)))
                    .arg(root.formatsLocale.toString(new Date(root.now), ClockHours.pattern(root.formatsLocale.timeFormat(Locale.LongFormat), Appearance.clockHours)))
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }
            Row {
                id: second
                readonly property string text: [Appearance.dateTimeText(new Date(root.now), root.formatsLocale),
                    Number(12345.67).toLocaleCurrencyString(root.formatsLocale), root.formatsLocale.toString(4567.89, "f", 2)].join(", ")
                x: Math.round((parent.width - width) / 2)
                y: formats.secondBaseline - shortDate.baselineOffset
                spacing: Tokens.settingsPreviewItemGap

                Text {
                    id: shortDate
                    textFormat: Text.PlainText
                    text: Appearance.dateTimeText(new Date(root.now), root.formatsLocale)
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }
                Text {
                    textFormat: Text.PlainText
                    text: Number(12345.67).toLocaleCurrencyString(root.formatsLocale)
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }
                Text {
                    textFormat: Text.PlainText
                    text: root.formatsLocale.toString(4567.89, "f", 2)
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }
            }
        }

        SettingsRow {
            title: qsTr("Region")
            ComboBox {
                inline: true
                accessibleName: qsTr("Region")
                model: root.regions.map(r => ({id: r.name, text: r.territory}))
                value: root.formats !== "auto" ? root.formats : root.uiLanguage
                onPicked: id => root.setRegion(id)
            }
        }
        SettingsRow {
            title: qsTr("First day of week")
            ComboBox {
                inline: true
                accessibleName: qsTr("First day of week")
                model: [{id: "auto", text: qsTr("Automatic (%1)").arg(root.formatsLocale.dayName(root.formatsLocale.firstDayOfWeek, Locale.LongFormat))}]
                    .concat(["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"].map((d, i) => ({id: d, text: Qt.locale().dayName(i, Locale.LongFormat)})))
                value: root.store.value("region.firstDayOfWeek")
                onPicked: id => root.store.set("region.firstDayOfWeek", id)
            }
        }
        SettingsRow {
            title: qsTr("Date format")
            valueText: root.formatsLocale.toString(root.sample, root.formatsLocale.dateFormat(Locale.ShortFormat))
        }
        SettingsRow {
            title: qsTr("Number format")
            valueText: root.formatsLocale.toString(1234567.89, "f", 2)
        }
        // The text-in-images row (ADR-0045 OC-2): Preview and Glance read the text and the QR codes of still images with
        // tesseract and zbarimg when they are installed (preview.textInImages; docs/specs/preview.md P13).
        SettingsRow {
            title: qsTr("Select Text in Images")
            subtitle: qsTr("Viewer and Glance recognise the text and QR codes in images, so you can copy the text or open the link.")
            Toggle {
                accessibleName: qsTr("Select Text in Images")
                checked: root.store.value("preview.textInImages")
                onToggled: c => root.store.set("preview.textInImages", c)
            }
        }
    }

    DevNote {
        system: root.system
    }
}
