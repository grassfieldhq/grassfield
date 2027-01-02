import QtQuick
import QtQuick.Templates as T

// Single-line text field (QtQuick.Templates TextField): a rounded field (white with a fine border in the light appearance;
// a translucent fill in the dark one), the I-beam pointer, the
// accent selection, the placeholder in the secondary colour, and the keyboard focus ring while it has the focus.
// Input method, selection, clipboard and accessibility (EditableText) are the template's; the right click's menu is TextMenu.
T.TextField {
    id: root

    property string accessibleName: ""
    // The field's shape and fill; SearchField makes it a capsule with a light fill and no border.
    property real fieldRadius: Tokens.radiusControl
    property color fieldColor: Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity) : Appearance.colors.windowBackground
    property bool fieldBorder: !Appearance.dark
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073): the field's height is whole device pixels (22 is 27.5
    // at 1.25), so a column of fields stays on the grid (UI audit of 2026-12-12, P9).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    implicitWidth: Math.max(implicitBackgroundWidth + leftInset + rightInset, contentWidth + leftPadding + rightPadding)
    implicitHeight: PixelGrid.snapUp(Math.max(Tokens.controlFieldHeight, implicitBackgroundHeight + topPadding + bottomPadding), root.pixelRatio)
    leftPadding: Tokens.spacingSm
    rightPadding: Tokens.spacingSm
    verticalAlignment: TextInput.AlignVCenter
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    selectByMouse: true
    // The selection survives the global menu taking the keyboard (Edit > Cut/Copy act on it).
    persistentSelection: true
    color: Appearance.colors.text
    // In an app window the placeholder is a lighter grey than the typed text, which still holds 4.5:1 on every field
    // fill there (colors.fieldPlaceholder, UI audit 2026-11-05 U4); on glass it keeps the material's secondary text, and
    // Increase Contrast makes it the text colour (textSecondary then is).
    placeholderTextColor: Appearance.fieldPlaceholder
    // A share of that colour (SearchField, in the toolbar of a window in the background).
    property real placeholderOpacity: 1
    selectionColor: Appearance.highlight
    selectedTextColor: Appearance.highlightText
    font.family: Appearance.fontFamily
    font.pixelSize: Tokens.typographyBodySize
    // A hidden password: half a dot between two dots (PasswordField). Not while empty: the placeholder is drawn in this font.
    font.letterSpacing: root.echoMode === TextInput.Password && root.length > 0 ? Tokens.controlPasswordDotGap : 0
    // Read-only while hidden or disabled: the accessibility text write (SetTextContents, InsertText) is refused with the keys. A
    // field that sets readOnly itself replaces this default (a read-only field is read-only whatever its state).
    readOnly: !root.visible || !root.enabled
    opacity: Appearance.dimsDisabled(root) ? Tokens.materialDisabledOpacity : 1
    Accessible.role: Accessible.EditableText
    Accessible.name: root.accessibleName !== "" ? root.accessibleName : root.placeholderText
    // Qt gives assistive technologies no name for a password text: the description, which it keeps, says which field it is.
    Accessible.description: root.echoMode === TextInput.Normal ? "" : root.Accessible.name
    // The caret, as the ring, only while the window has the keyboard (a sheet shown without it: PasswordField.keyboardHere).
    cursorVisible: root.activeFocus && !root.readOnly && root.Window.active

    // A hidden or disabled field never takes input, whoever gives it the focus: every key but Tab, Backtab and Escape is
    // swallowed, on press and on release. (AppKit: such a field resigns first responder, and ending the edit commits it as
    // on any focus-out: FocusGuard hands the focus on.)
    Keys.onPressed: event => {
        if ((!root.visible || !root.enabled) && !ActivationKeys.propagates(event.key))
            event.accepted = true;
    }
    Keys.onReleased: event => {
        if ((!root.visible || !root.enabled) && !ActivationKeys.propagates(event.key))
            event.accepted = true;
    }

    TextCursor {}
    FocusGuard {}
    Keys.forwardTo: [textMenu]
    TextMenu {
        id: textMenu
    }

    // The placeholder, in the secondary colour while the field is empty: the template does not draw it (a style must), so a
    // field's hint (a sheet's "~/Documents", Search) showed nothing (ADR-0039 step 14).
    Text {
        objectName: "placeholder"
        x: root.leftPadding
        y: root.topPadding
        width: root.width - root.leftPadding - root.rightPadding
        height: root.height - root.topPadding - root.bottomPadding
        textFormat: Text.PlainText
        text: root.placeholderText
        font: root.font
        color: root.placeholderTextColor
        opacity: root.placeholderOpacity
        verticalAlignment: root.verticalAlignment
        horizontalAlignment: root.horizontalAlignment
        elide: Text.ElideRight
        visible: root.length === 0 && root.preeditText === "" && (!root.activeFocus || root.horizontalAlignment !== Qt.AlignHCenter)
        Accessible.ignored: true
    }

    // The shared field box (FieldFrame), the one PasswordField draws too.
    background: FieldFrame {
        fieldRadius: root.fieldRadius
        color: root.fieldColor
        fieldBorder: root.fieldBorder
        ringShown: root.activeFocus && root.Window.active
    }
}
