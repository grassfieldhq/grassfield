pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.services
import qs.widgets
import "../../Weather.js" as WeatherLogic

// Weather widget (ADR-0045 OC-14; UI audit 2026-12-09, 5.3; owner decision Q-35): a tile of Highland Mist like every widget
// (the host's panel class, cahier des charges § 6.12), read as one glance from the top: the condition's glyph from the shared
// symbol set (Grassfield's own `cloud*`, `sun`, `moon` line glyphs, in the accent ink of the Mist) with the condition in a
// word beside it; at the foot of the tile the temperature, the day's high and low in words ("High 14°, low 7°") and the place.
// The temperature is a figure in Inter Display with tabular digits: Fraunces is for the clock, never for a reading like this
// one (R-5.3.2). Medium adds, right of a hairline, the next forecast slots as a list (time, glyph, temperature), one row
// each (wttr.in gives one every three hours). The data is the shared WeatherSampler's (wttr.in's report for Omarchy's saved
// place); this widget only shows it and, while it is shown and placed (never as a gallery preview), counts as one of its
// users. States (docs/design-system.md section 12.20): the first report on its way is the shared Spinner alone; no report
// and a failure is the StateMessage ("Weather unavailable", or the one offline sentence); a failure after a report keeps the
// last values in the secondary colour and says the state in the condition's place. °F for formats chosen in Settings
// that use it (region.formats: the United States'), else for a system that measures in US units (LC_MEASUREMENT). Texts go
// through qsTranslate with this file's context, as the Clock does (Registry.qml: qsTr stayed English in the first moments of
// a French session).
WidgetBase {
    id: root

    readonly property var report: WeatherSampler.report
    readonly property string status: WeatherSampler.status
    readonly property bool greyed: status === "unavailable"
    readonly property bool fahrenheit: WeatherLogic.fahrenheitFor(Settings.regionFormats, WeatherLogic.measurementLocale(Quickshell.env("LC_ALL"), Quickshell.env("LC_MEASUREMENT"), Quickshell.env("LANG")))
    readonly property var current: report ? report.current : null
    readonly property var now: current ? WeatherLogic.condition(current.code, current.night) : ({key: "unknown", symbol: "cloud"})
    readonly property string placeText: WeatherSampler.place !== "" ? WeatherSampler.place : qsTranslate("Weather", "Current Location")
    readonly property string tempText: WeatherLogic.tempText(current ? WeatherLogic.pick({c: current.tempC, f: current.tempF}, fahrenheit) : null)
    // The day's high and low in words (UI audit 2026-12-09, 5.3: no "H: L:" shorthand).
    readonly property string rangeText: report && report.high && report.low ? qsTranslate("Weather", "High %1, low %2").arg(WeatherLogic.tempText(WeatherLogic.pick(report.high, fahrenheit))).arg(WeatherLogic.tempText(WeatherLogic.pick(report.low, fahrenheit))) : ""
    // The first report is on its way: the shared Spinner alone, in the middle of the tile (no word: the tile is small; its
    // accessible name says it). UI audit 2026-12-09, section 10.6: a loading state is the Spinner, not a word.
    readonly property bool loading: status === "loading" && !root.preview
    // What keeps the weather from being known: the one offline sentence of every surface when this computer is offline, else
    // "Weather unavailable"; "" while it is known or loading.
    readonly property string stateText: status !== "unavailable" ? "" : WeatherSampler.offline ? qsTranslate("Weather", "This computer is offline")
        : WeatherSampler.placeUnknown ? qsTranslate("Weather", "Place not found") : qsTranslate("Weather", "Weather unavailable")
    // A failure with nothing known yet: the StateMessage stands for the whole tile.
    readonly property bool stateOnly: root.report === null && root.stateText !== ""
    // The line beside the glyph: the state when there is one, else the condition in a word.
    readonly property string conditionText: stateText !== "" ? stateText : report && current ? root.conditionName(now.key, current.night) : ""
    // The values of a report that is no longer current (a failure after a report) are drawn in the secondary colour; the line
    // beside the glyph says why in words (never colour alone).
    readonly property color figureColor: root.greyed ? Appearance.colors.textSecondary : Appearance.colors.text
    // The next forecast slots (medium).
    readonly property var slots: {
        if (!report)
            return [];
        const out = [];
        for (const h of report.hours.slice(0, Tokens.widgetWeatherHours))
            out.push({label: root.slotLabel(h.minutes), symbol: WeatherLogic.condition(h.code, h.night).symbol, temp: WeatherLogic.tempText(WeatherLogic.pick(h, fahrenheit))});
        return out;
    }
    // Tomorrow and the day after (large): the day's name, the condition of its middle, its high and its low.
    readonly property var dayRows: {
        if (!report || !root.isLarge)
            return [];
        return report.days.map((d, i) => ({
                    label: i === 0 ? qsTranslate("Weather", "Tomorrow") : root.dayLabel(d.date),
                    symbol: WeatherLogic.condition(d.code, false).symbol,
                    word: root.conditionName(WeatherLogic.condition(d.code, false).key, false),
                    high: WeatherLogic.tempText(WeatherLogic.pick(d.high, fahrenheit)),
                    low: WeatherLogic.tempText(WeatherLogic.pick(d.low, fahrenheit))
                }));
    }
    // A large tile: the medium one above, the next days under it.
    readonly property bool wide: root.isMedium || root.isLarge
    readonly property real topHeight: root.isLarge ? (root.height - Tokens.widgetGap) / 2 : root.height
    // The part of the tile the current weather takes: all of a small tile, the left half of a medium one.
    readonly property real nowWidth: root.isSmall ? root.width - 2 * root.padding : (root.width - 3 * root.padding) / 2

    Accessible.role: Accessible.StaticText
    Accessible.name: report ? qsTranslate("Weather", "Weather, %1, %2, %3").arg(placeText).arg(tempText).arg(conditionText) + (rangeText !== "" ? ", " + rangeText : "")
        : qsTranslate("Weather", "Weather, %1").arg(root.loading ? qsTranslate("Weather", "Loading…") : stateText !== "" ? stateText : placeText)

    // The conditions in words, in sentence case (docs/design-system.md section 13: a state line takes no full stop).
    function conditionName(key: string, night: bool): string {
        switch (key) {
        case "clear":
            return night ? qsTranslate("Weather", "Clear") : qsTranslate("Weather", "Sunny");
        case "partlyCloudy":
            return qsTranslate("Weather", "Partly cloudy");
        case "cloudy":
            return qsTranslate("Weather", "Cloudy");
        case "fog":
            return qsTranslate("Weather", "Fog");
        case "drizzle":
            return qsTranslate("Weather", "Drizzle");
        case "freezingDrizzle":
            return qsTranslate("Weather", "Freezing drizzle");
        case "rain":
            return qsTranslate("Weather", "Rain");
        case "heavyRain":
            return qsTranslate("Weather", "Heavy rain");
        case "freezingRain":
            return qsTranslate("Weather", "Freezing rain");
        case "sleet":
            return qsTranslate("Weather", "Sleet");
        case "snow":
            return qsTranslate("Weather", "Snow");
        case "heavySnow":
            return qsTranslate("Weather", "Heavy snow");
        case "blowingSnow":
            return qsTranslate("Weather", "Blowing snow");
        case "blizzard":
            return qsTranslate("Weather", "Blizzard");
        case "thunderstorms":
            return qsTranslate("Weather", "Thunderstorms");
        }
        return "";
    }

    // A forecast slot's time in the place's own hours, written as the formats write a time (the locale's short time format:
    // "6:00 PM", "18:00").
    function slotLabel(minutes: int): string {
        const d = new Date(2000, 0, 1, Math.floor(minutes / 60) % 24, minutes % 60);
        return Qt.locale().toString(d, Qt.locale().timeFormat(Locale.ShortFormat));
    }

    // A day of the report ("2026-12-27") by its name in the week, its first letter a capital as the row's first word.
    function dayLabel(date: string): string {
        const p = date.split("-");
        const name = Qt.locale().standaloneDayName(new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2])).getDay(), Locale.LongFormat);
        return name.charAt(0).toUpperCase() + name.slice(1);
    }

    // Counts with the shared sampler while shown and placed. Deferred: the host gives `preview` and `active` just after the
    // widget is made, and a preview must never count, even for a moment (a count starts a fetch).
    property bool registered: false
    function register(): void {
        const want = root.active && !root.preview;
        if (want === registered)
            return;
        registered = want;
        WeatherSampler.users += want ? 1 : -1;
    }
    onActiveChanged: register()
    onPreviewChanged: register()
    Component.onCompleted: Qt.callLater(register)
    Component.onDestruction: {
        if (registered)
            WeatherSampler.users -= 1;
    }

    // The first report on its way.
    Spinner {
        objectName: "weatherSpinner"
        anchors.centerIn: parent
        visible: root.loading
        running: root.loading
        color: Appearance.colors.textSecondary
        Accessible.ignored: true
    }

    // Nothing known and a failure: the shared state form, centred in the tile.
    StateMessage {
        objectName: "weatherState"
        anchors.fill: parent
        visible: root.stateOnly
        glyph: "cloud"
        text: root.stateText
        color: Appearance.colors.textSecondary
        Accessible.ignored: true
    }

    Item {
        id: composition
        objectName: "weatherNow"
        anchors.fill: parent
        visible: !root.loading && !root.stateOnly

        // Top: the condition's glyph and its word beside it (two lines at most: French "Partiellement nuageux").
        Item {
            x: root.padding
            y: root.padding
            width: root.nowWidth
            height: Math.max(glyph.height, word.height)

            Icon {
                followsText: false
                id: glyph
                objectName: "weatherGlyph"
                name: root.now.symbol
                size: Tokens.widgetWeatherSymbolSize
                color: root.greyed ? Appearance.colors.textSecondary : Appearance.colors.accentGlass
            }

            WidgetLabel {
                id: word
                objectName: "weatherWord"
                anchors.left: glyph.right
                anchors.leftMargin: Tokens.spacingSm
                anchors.right: parent.right
                // Centred on the glyph while it holds on one line; a second line hangs from the glyph's top.
                y: lineCount > 1 ? 0 : Math.round((glyph.height - height) / 2)
                visible: text !== ""
                text: root.conditionText
                size: Tokens.typographyHeadlineSize
                font.weight: Tokens.typographyTitleWeight
                wrapMode: Text.WordWrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                maximumLineCount: 2
            }
        }

        // Foot: the temperature, the high and low in words, the place.
        Column {
            x: root.padding
            y: root.topHeight - root.padding - height
            width: root.nowWidth
            spacing: 0

            WidgetLabel {
                objectName: "weatherTemp"
                width: parent.width
                text: root.tempText
                size: Tokens.widgetBigSize
                font.weight: Tokens.typographyMenuWeight
                font.features: {"tnum": 1}
                color: root.figureColor
            }

            WidgetLabel {
                objectName: "weatherRange"
                width: parent.width
                visible: text !== ""
                text: root.rangeText
                size: Tokens.typographyCalloutSize
                font.features: {"tnum": 1}
                // A wide pair (two negative two-digit values, three-digit °F) shrinks toward the caption size to fit the line.
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: Tokens.typographyCaptionSize
                color: Appearance.colors.textSecondary
            }

            // The place, with the location glyph before it when wttr.in found it from the IP address.
            Row {
                width: parent.width
                spacing: Tokens.spacingXs

                Icon {
                    followsText: false
                    id: arrow
                    anchors.verticalCenter: placeLabel.verticalCenter
                    visible: WeatherSampler.byIp
                    name: "location-fill"
                    size: Tokens.widgetWeatherArrowSize
                    color: Appearance.colors.textSecondary
                }

                WidgetLabel {
                    id: placeLabel
                    objectName: "weatherPlace"
                    width: parent.width - (arrow.visible ? arrow.width + parent.spacing : 0)
                    text: root.placeText
                    size: Tokens.typographyCaptionSize
                    color: Appearance.colors.textSecondary
                }
            }
        }

        // Medium: a hairline, then the next slots as a list, one row each, spread over the tile's height.
        Rectangle {
            visible: root.wide
            x: Math.round(root.padding + root.nowWidth + root.padding / 2)
            y: root.padding
            // One device pixel at every scale (UI audit 2026-11-05 U37).
            width: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
            height: root.topHeight - 2 * root.padding
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        // Large: a hairline across, then a row a day.
        Column {
            objectName: "weatherDays"
            visible: root.dayRows.length > 0
            x: root.padding
            y: root.topHeight
            width: root.width - 2 * root.padding

            Rectangle {
                width: parent.width
                height: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
                color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }

            Repeater {
                model: root.dayRows

                Item {
                    id: day

                    required property var modelData

                    width: root.width - 2 * root.padding
                    height: (root.height - root.topHeight - root.padding) / 2

                    Icon {
                        id: dayGlyph
                        followsText: false
                        anchors.verticalCenter: parent.verticalCenter
                        name: day.modelData.symbol
                        size: Tokens.widgetWeatherSymbolSize
                        color: root.greyed ? Appearance.colors.textSecondary : Appearance.colors.accentGlass
                    }

                    Column {
                        anchors.left: dayGlyph.right
                        anchors.leftMargin: Tokens.spacingMd
                        anchors.right: dayTemps.left
                        anchors.rightMargin: Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter

                        WidgetLabel {
                            width: parent.width
                            text: day.modelData.label
                            font.weight: Tokens.typographyTitleWeight
                            color: root.figureColor
                        }

                        WidgetLabel {
                            width: parent.width
                            text: day.modelData.word
                            size: Tokens.typographyCalloutSize
                            color: Appearance.colors.textSecondary
                        }
                    }

                    WidgetLabel {
                        id: dayTemps
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTranslate("Weather", "High %1, low %2").arg(day.modelData.high).arg(day.modelData.low)
                        size: Tokens.typographyCalloutSize
                        font.features: {"tnum": 1}
                        elide: Text.ElideNone
                        color: root.figureColor
                    }
                }
            }
        }

        Column {
            id: list
            objectName: "weatherSlots"
            visible: root.wide && root.slots.length > 0
            x: root.width - root.padding - width
            y: root.padding
            width: root.nowWidth
            height: root.topHeight - 2 * root.padding

            Repeater {
                model: root.slots

                Item {
                    id: slot

                    required property var modelData

                    width: list.width
                    height: list.height / Math.max(1, Tokens.widgetWeatherHours)

                    WidgetLabel {
                        anchors.left: parent.left
                        anchors.right: slotGlyph.left
                        anchors.rightMargin: Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        text: slot.modelData.label
                        size: Tokens.typographyCalloutSize
                        font.features: {"tnum": 1}
                        color: Appearance.colors.textSecondary
                    }

                    Icon {
                        followsText: false
                        id: slotGlyph
                        anchors.right: slotTemp.left
                        anchors.rightMargin: Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        name: slot.modelData.symbol
                        size: Tokens.widgetWeatherHourSymbolSize
                        color: root.figureColor
                    }

                    WidgetLabel {
                        id: slotTemp
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        // Room for "-12°" in every row, so the glyphs stand in one column.
                        width: slotMetrics.advanceWidth("-00°")
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideNone
                        text: slot.modelData.temp
                        font.features: {"tnum": 1}
                        color: root.figureColor

                        FontMetrics {
                            id: slotMetrics
                            font: slotTemp.font
                        }
                    }
                }
            }
        }
    }
}
