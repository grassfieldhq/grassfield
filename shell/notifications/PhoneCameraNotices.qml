import qs.services
import QtQuick
import Quickshell

// What the phone as a camera tells when its panel may not be there (docs/specs/phone-camera.md PC7): the documents that came, and a camera that
// went away while the apps were using it. Here because the services do not import the Feed.
Scope {
    Connections {
        target: PhoneCamera

        function onWritten(paths: var): void {
            const name = paths[0].slice(paths[0].lastIndexOf("/") + 1);
            Notifications.postInternalChoice(paths.length === 1 ? qsTr("The document is in Downloads") : qsTr("%n document(s) in Downloads", "", paths.length), name, qsTranslate("PhoneCameraNotices", "Open"), () => PhoneCamera.openDocument(paths[0]));
        }

        function onLost(why: string): void {
            Notifications.postInternalAction(qsTr("The phone’s camera is off"), why === "long" ? qsTr("It was on for twelve hours.") : qsTr("The phone no longer answers. Click for a new code."), () => PhoneCamera.open("camera"));
        }
    }
}
