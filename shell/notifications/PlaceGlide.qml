import QtQuick
import Grassfield.Ui

// Keeps an item of the Feed where it is on screen when the column above it changes (a card cleared, a timer that ends, a group opened), and
// glides it to its place, as the cards do (NotificationList): bind `at` to the item's y, and the y of a Translate to `value`. Everything
// under the change then moves as one (VQ-066, VQ-070).
Glide {
    id: root

    required property real at
    // Not during the first layout, nor under Reduce Motion: it is at its place at once.
    required property bool moves
    property real last: NaN

    onAtChanged: {
        if (root.moves && !isNaN(root.last))
            root.displace(root.last - root.at);
        root.last = root.at;
    }
}
