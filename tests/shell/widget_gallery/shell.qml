pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import Quickshell
import qs.services
import qs.widgets

// The widget gallery's list (docs/specs/widgets.md item 3; VQ-071), offscreen (scripts/dev/test.sh: `qs -p tests/shell/widget_gallery`,
// `dev-session` marker; prints "widget-gallery: PASS" or the failures). Checks:
// - the list goes on to the panel's edge: a row that is cut above it, over an empty strip, looks broken;
// - at its end the last row stands clear of that edge;
// - a note at the foot has its place, and the list ends above it.
ShellRoot {
    id: root

    property var failures: []

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function named(item: Item, name: string): Item {
        if (item.objectName === name)
            return item;
        for (const c of item.children) {
            const found = root.named(c, name);
            if (found !== null)
                return found;
        }
        return null;
    }

    FloatingWindow {
        implicitWidth: gallery.width
        implicitHeight: gallery.height

        WidgetGallery {
            id: gallery
            width: Tokens.widgetGalleryWidth
            height: 616
            screenName: "OFF-1"
        }
    }

    Timer {
        interval: 800
        running: true
        onTriggered: {
            const list = root.named(gallery, "galleryList") as Flickable;
            root.check("the widgets do not all fit (" + list.contentHeight + ")", list.contentHeight > list.height);
            root.check("the list goes on to the panel's edge (" + (list.y + list.height) + " of " + gallery.height + ")", list.y + list.height === gallery.height);
            list.contentY = list.contentHeight - list.height;
            const rows = list.contentItem.children[0];
            const end = rows.mapToItem(gallery, 0, rows.height).y;
            root.check("its end stands clear of it (" + end + ")", end === gallery.height - Tokens.spacingLg);
            gallery.note = "Added to the Feed: Clock";
            root.check("a note has its place under the list (" + (list.y + list.height) + ")", list.y + list.height < gallery.height - 2 * Tokens.spacingMd);
            console.info(root.failures.length === 0 ? "widget-gallery: PASS" : "widget-gallery: FAIL " + root.failures.join("; "));
            Qt.quit();
        }
    }
}
