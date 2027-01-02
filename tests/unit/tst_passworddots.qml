import QtQuick
import QtTest
import Grassfield.Ui

// A hidden password's dots stand apart, in the two fields that hide one (VQ-044: one pixel stood between them, and the caret touched the
// last one); the shown password and the placeholder keep the typeface's own spacing.
TestCase {
    id: testCase
    name: "PasswordDots"
    when: windowShown
    width: 300
    height: 120

    PasswordField {
        id: password
        width: 220
        accessibleName: "Password"
    }
    TextField {
        id: field
        y: 60
        width: 220
        echoMode: TextInput.Password
        placeholderText: "Password"
    }
    TextMetrics {
        id: dot
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        text: "●"
    }

    function inputOf(item): var {
        if (item.echoMode !== undefined && item.positionToRectangle !== undefined)
            return item;
        for (const child of item.children) {
            const found = testCase.inputOf(child);
            if (found)
                return found;
        }
        return null;
    }
    // The room between the edges of two dots (the metrics round the dot up to whole pixels: a little more is seen).
    function gap(input): real {
        const step = input.positionToRectangle(2).x - input.positionToRectangle(1).x;
        return step - dot.tightBoundingRect.width;
    }

    function test_gap_data(): var {
        return [
            {
                tag: "PasswordField",
                item: password
            },
            {
                tag: "TextField",
                item: field
            }
        ];
    }
    function test_gap(row: var): void {
        const input = testCase.inputOf(row.item);
        verify(input);
        input.text = "abcd";
        const room = testCase.gap(input);
        verify(room >= dot.tightBoundingRect.width * 0.3, `${room} px between two dots of ${dot.tightBoundingRect.width} px`);
        input.text = "";
    }
    function test_shownAndEmpty(): void {
        password.reveal = true;
        compare(testCase.inputOf(password).font.letterSpacing, 0);
        password.reveal = false;
        field.text = "a";
        verify(field.font.letterSpacing > 0);
        field.text = "";
        compare(field.font.letterSpacing, 0, "the placeholder is drawn in the field's font");
        field.echoMode = TextInput.Normal;
        field.text = "a";
        compare(field.font.letterSpacing, 0);
        field.echoMode = TextInput.Password;
        field.text = "";
    }
}
