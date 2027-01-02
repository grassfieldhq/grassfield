pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// A slider with its labels under it (the Dock's Size, Tracking speed), the control of a slider row (SettingsRow.wide: the row
// holds the title). A label sits centred on its place along the track; when a longer language makes it reach into the label
// before it, it moves right to keep a gap (the last one stays against the track's end), and one that cannot fit whole inside
// the track is left out: two labels never overlap and none leaves the track.
Item {
    id: root

    // The slider's accessible name: the row's title.
    property string title: ""
    property alias slider: control
    // The labels: [{text, at}] with `at` 0 to 1 along the knob's travel, in rising order; 0 starts at the track's start, 1
    // ends at its end, any other is centred on its place.
    property var labels: []

    // The labels dim with the slider, which dims itself (Appearance.dimsDisabled).
    readonly property bool dimmed: {
        void root.enabled;
        return Appearance.dimsDisabled(control);
    }

    signal moved(real value)

    implicitWidth: Tokens.settingsRowWideControlMinWidth
    implicitHeight: control.height + Tokens.settingsDockSliderLabelGap + labelMetrics.height

    // Lay the labels out. The first and last labels sit at the track's ends, a middle one is centred on its place, moved right
    // to keep a gap from the label before it. A label that does not fit whole between its neighbours and the track's ends is
    // not shown (the first and last come first, then the middle ones in order); the slider's own name and value still tell it.
    function layout(): void {
        const gap = Tokens.settingsSliderLabelGap;
        const n = labelRepeater.count;
        const items = [];
        for (let i = 0; i < n; i++)
            items.push(labelRepeater.itemAt(i));
        if (items.some(l => !l) || root.labels.length !== n)
            return;
        const order = [];
        if (n > 0)
            order.push(0);
        if (n > 1)
            order.push(n - 1);
        for (let i = 1; i < n - 1; i++)
            order.push(i);
        const placed = [];
        for (const i of order) {
            const label = items[i];
            const at = root.labels[i].at;
            let x = at === 0 ? 0 : at === 1 ? root.width - label.width : Math.round((control.knobWidth / 2 + at * control.travel - label.width / 2) * 2) / 2;
            // The nearest label shown on each side.
            let before = null;
            let after = null;
            for (const j of placed) {
                if (j < i && (before === null || j > before))
                    before = j;
                if (j > i && (after === null || j < after))
                    after = j;
            }
            if (before !== null)
                x = Math.max(x, items[before].x + items[before].width + gap);
            const fits = x >= 0 && x + label.width <= root.width && (after === null || x + label.width + gap <= items[after].x);
            label.visible = fits;
            if (fits) {
                label.x = x;
                placed.push(i);
            }
        }
    }

    // After the slider's own width and travel settle (they follow this item's width).
    onWidthChanged: Qt.callLater(root.layout)

    Connections {
        target: control

        function onTravelChanged(): void {
            root.layout();
        }
    }

    // The labels' line height, for the control's own height.
    FontMetrics {
        id: labelMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }

    Slider {
        id: control
        width: parent.width
        accessibleName: root.title
        onMoved: v => root.moved(v)
    }

    Repeater {
        id: labelRepeater
        model: root.labels

        delegate: Text {
            required property var modelData
            y: control.height + Tokens.settingsDockSliderLabelGap
            textFormat: Text.PlainText
            text: modelData.text
            color: Appearance.withAlpha(Appearance.colors.text, root.dimmed ? Tokens.materialDisabledOpacity : 1)
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            onWidthChanged: root.layout()
        }

        onItemAdded: root.layout()
    }
}
