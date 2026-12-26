pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import qs.services
import qs.widgets
import "../../Calendar.js" as CalendarMath

// Calendar widget (UI audit 2026-12-09, 5.3; owner decision Q-35: Grassfield's own composition): today's day as the
// widgets say a day (the weekday in the accent ink of the Mist, the date as a figure, the month and year under it, as the
// Clock widget), and today marked in its week by the horizon line, the 2 px line of the active window and the Dock
// (cahier des charges R-4.1.8): a short line of colors.accentLine under today's date, which is also set in the title
// weight (a shape and a weight, never colour alone). Small: the day, and at its foot the strip of this week's seven dates.
// Medium: the day at the left; right of it the month, the week of today on a row plate (the row role of docs/design-system.md
// section 6.1), the other weeks bare, days of the neighbouring months not drawn. Large: the month and year over the same
// month, full width. The first weekday comes from Settings > General > Language & Region (region.firstDayOfWeek, else the
// formats'). Texts go through qsTranslate with this file's context, as the Clock does.
WidgetBase {
    id: root

    readonly property date now: FixedTime.date(clock.date)
    // The formats (region.formats) are Qt.locale() once the Translator applied them; reading the key here re-evaluates the
    // binding when they change.
    readonly property int firstDay: CalendarMath.firstDay(Settings.regionFirstDayOfWeek, Settings.regionFormats !== "auto" ? Qt.locale(Settings.regionFormats).firstDayOfWeek : Qt.locale().firstDayOfWeek)
    readonly property var weeks: CalendarMath.monthGrid(now.getFullYear(), now.getMonth(), firstDay)
    readonly property var order: CalendarMath.weekdayOrder(firstDay)
    readonly property string monthText: Qt.locale().toString(now, "MMMM yyyy")
    // The row of the month that holds today, and that week's seven cells.
    readonly property int todayWeek: root.weeks.findIndex(week => week.some(cell => cell.inMonth && cell.day === root.now.getDate()))
    readonly property var thisWeek: root.todayWeek >= 0 ? root.weeks[root.todayWeek] : []
    // The day's column, left of the month (medium) or the whole tile (small).
    readonly property real dayWidth: root.isMedium ? Math.min(root.width * Tokens.widgetDateColumnRatio, Tokens.widgetCell - root.padding) : root.width - 2 * root.padding

    WallClock {
        id: clock
        enabled: root.active
    }

    Accessible.role: Accessible.StaticText
    Accessible.name: qsTranslate("Calendar", "Calendar, %1").arg(Qt.locale().toString(now, Qt.locale().dateFormat(Locale.LongFormat)))

    // One date of a week: its number, today in the title weight over the horizon line.
    component DayCell: Item {
        id: cell

        property var cellData: ({day: 0, inMonth: false})
        // A day of a neighbouring month is drawn in the secondary colour (the week strip) or not at all (the month).
        property bool showOther: false
        property real size: Tokens.typographyCaptionSize
        readonly property bool today: cell.cellData.inMonth && cell.cellData.day === root.now.getDate()

        WidgetLabel {
            id: number
            anchors.centerIn: parent
            visible: cell.cellData.inMonth || cell.showOther
            text: String(cell.cellData.day)
            size: cell.size
            elide: Text.ElideNone
            font.features: {"tnum": 1}
            font.weight: cell.today ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
            color: cell.cellData.inMonth ? Appearance.colors.text : Appearance.colors.textSecondary
        }

        Rectangle {
            objectName: "todayLine"
            visible: cell.today
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: number.bottom
            width: Math.max(number.contentWidth, cell.width / 2)
            height: Tokens.windowActiveLineHeight
            radius: height / 2
            color: Appearance.colors.accentLine
        }
    }

    // Small and medium: the day.
    Column {
        visible: !root.isLarge
        x: root.padding
        y: root.padding
        width: root.dayWidth
        spacing: 0

        WidgetLabel {
            width: parent.width
            text: Qt.locale().toString(root.now, "dddd")
            color: Appearance.colors.accentGlass
            size: Tokens.typographyHeadlineSize
            font.weight: Tokens.typographyTitleWeight
        }

        WidgetLabel {
            objectName: "calendarDay"
            width: parent.width
            text: String(root.now.getDate())
            size: Tokens.widgetBigSize
            font.weight: Tokens.typographyMenuWeight
            font.features: {"tnum": 1}
        }

        // The month with its year; the month alone where both have no room (a larger text size).
        TextMetrics {
            id: monthMetrics
            font: monthLabel.font
            text: root.monthText
        }

        WidgetLabel {
            id: monthLabel
            width: parent.width
            text: root.isSmall || Math.ceil(monthMetrics.advanceWidth) > width ? Qt.locale().toString(root.now, "MMMM") : root.monthText
            size: Tokens.typographyCalloutSize
            color: Appearance.colors.textSecondary
        }
    }

    // Small: this week's seven dates along the foot of the tile.
    Row {
        objectName: "weekStrip"
        visible: root.isSmall
        x: root.padding
        y: root.height - root.padding - height
        width: root.width - 2 * root.padding
        height: Tokens.typographyCaptionSize * 2

        Repeater {
            model: root.isSmall ? root.thisWeek : []

            DayCell {
                required property var modelData

                width: parent.width / 7
                height: parent.height
                cellData: modelData
                showOther: true
            }
        }
    }

    // Medium and large: the month.
    Item {
        id: month

        visible: !root.isSmall
        x: root.isLarge ? root.padding : root.padding + root.dayWidth + root.padding
        y: root.padding
        width: root.width - x - root.padding
        height: root.height - 2 * root.padding

        WidgetLabel {
            id: title
            visible: root.isLarge
            width: parent.width
            text: root.monthText
            size: Tokens.typographyHeadlineSize
            font.weight: Tokens.typographyTitleWeight
        }

        Item {
            id: grid

            // Six rows of weeks at most, under the weekday initials: the grid keeps its height whatever the month.
            readonly property real cellW: width / 7
            readonly property real cellH: height / 7

            y: title.visible ? title.height + Tokens.spacingSm : 0
            width: parent.width
            height: parent.height - y

            Row {
                Repeater {
                    model: root.order

                    WidgetLabel {
                        required property int modelData

                        width: grid.cellW
                        height: grid.cellH
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: Qt.locale().dayName(modelData, Locale.NarrowFormat)
                        color: Appearance.colors.textSecondary
                        size: Tokens.typographyCaptionSize
                    }
                }
            }

            // The week of today on a row plate, behind its dates.
            Rectangle {
                objectName: "todayWeekPlate"
                visible: root.todayWeek >= 0
                y: (root.todayWeek + 1) * grid.cellH
                width: grid.width
                height: grid.cellH
                radius: Tokens.radiusHighlight
                color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
            }

            Repeater {
                model: root.weeks.length

                Row {
                    id: week

                    required property int index

                    y: (week.index + 1) * grid.cellH

                    Repeater {
                        model: root.weeks[week.index]

                        DayCell {
                            required property var modelData

                            width: grid.cellW
                            height: grid.cellH
                            cellData: modelData
                        }
                    }
                }
            }
        }
    }
}
