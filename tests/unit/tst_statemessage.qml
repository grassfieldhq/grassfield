import QtQuick
import QtTest
import Grassfield.Ui

// StateMessage (UI audit 2026-12-09, section 10.6; docs/design-system.md section 12, States): the one component of an empty,
// loading, failed, missing-service or offline view. One sentence at body size in the secondary colour, the Spinner in the
// glyph's place while busy, an action, and the raw text only behind Show Details.
TestCase {
    id: tc
    name: "StateMessage"
    width: 480
    height: 320
    visible: true
    when: windowShown

    Component {
        id: maker
        StateMessage {
            width: tc.width
            height: tc.height
        }
    }

    SignalSpy {
        id: actionSpy
        signalName: "actionTriggered"
    }

    function find(item: var, name: string): var {
        if (item.objectName === name)
            return item;
        for (let i = 0; i < item.children.length; i++) {
            const hit = find(item.children[i], name);
            if (hit)
                return hit;
        }
        return null;
    }

    function spinnerIn(item: var): var {
        for (let i = 0; i < item.children.length; i++) {
            const c = item.children[i];
            if (c.running !== undefined && c.step !== undefined)
                return c;
            const hit = spinnerIn(c);
            if (hit)
                return hit;
        }
        return null;
    }

    function test_sentence() {
        const m = createTemporaryObject(maker, tc, {text: "No notifications"});
        const s = find(m, "stateSentence");
        verify(s !== null);
        compare(s.text, "No notifications");
        compare(s.font.pixelSize, Tokens.typographyBodySize, "the sentence is at body size");
        compare(String(s.color), String(Appearance.windowSecondary), "in the secondary colour of its surface");
        compare(s.horizontalAlignment, Text.AlignHCenter, "centred by default");
        verify(s.width <= Tokens.stateMessageMaxWidth, "within its text column");
        compare(m.Accessible.role, Accessible.StaticText);
        compare(m.Accessible.name, "No notifications");
        verify(!find(m, "stateDetail").visible, "no detail line without a detail");
        verify(!find(m, "stateAction").visible, "no button without an action");
        verify(!find(m, "stateDisclose").visible, "no Show Details without details");
    }

    function test_leading() {
        const m = createTemporaryObject(maker, tc, {text: "The change could not be made.", leading: true});
        const s = find(m, "stateSentence");
        compare(s.horizontalAlignment, Text.AlignLeft, "a leading message starts at its column's edge");
        compare(s.width, m.width, "and takes the whole width, without padding");
    }

    function test_busy() {
        const m = createTemporaryObject(maker, tc, {text: "Searching for networks…", busy: true});
        const sp = spinnerIn(m);
        verify(sp !== null, "the shared Spinner");
        verify(sp.visible && sp.running, "runs while busy");
        compare(m.Accessible.role, Accessible.ProgressBar);
        m.busy = false;
        verify(!sp.visible && !sp.running, "and goes when it is done");
    }

    function test_detailAndAction() {
        const m = createTemporaryObject(maker, tc, {text: "No paired devices", detail: "Pair a device in Bluetooth Settings.", actionText: "Bluetooth Settings…"});
        compare(find(m, "stateDetail").font.pixelSize, Tokens.typographyCalloutSize, "the detail is a callout");
        compare(m.Accessible.name, "No paired devices Pair a device in Bluetooth Settings.");
        const b = find(m, "stateAction");
        verify(b.visible);
        compare(b.Accessible.name, "Bluetooth Settings…", "the action is named");
        actionSpy.target = m;
        actionSpy.clear();
        mouseClick(b);
        compare(actionSpy.count, 1, "the button triggers the action");
    }

    function test_detailsOnlyOnRequest() {
        const m = createTemporaryObject(maker, tc, {text: "The change could not be made.", alert: true, details: "wpctl: Connection refused"});
        compare(m.Accessible.role, Accessible.AlertMessage, "a failure is an alert");
        const raw = find(m, "stateDetails");
        const d = find(m, "stateDisclose");
        verify(d.visible, "Show Details is offered");
        verify(!raw.visible, "the raw text is not shown at first");
        verify(find(m, "stateSentence").text.indexOf("wpctl") < 0, "the sentence never carries the raw text");
        mouseClick(d);
        verify(raw.visible, "Show Details reveals it");
        compare(raw.text, "wpctl: Connection refused");
        verify(raw.readOnly, "read-only");
        compare(raw.textFormat, TextEdit.PlainText, "plain text");
        m.details = "another failure";
        verify(!m.detailsShown, "a new failure closes the details of the last one");
    }

    function test_glyph() {
        const m = createTemporaryObject(maker, tc, {text: "This computer is offline.", glyph: "wifi-off"});
        verify(spinnerIn(m) === null || !spinnerIn(m).visible, "no spinner when not busy");
    }
}
