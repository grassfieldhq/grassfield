import QtQuick
import QtTest
import "../../apps/settings/qml/System.js" as System
import "../../shell/services/AppVolumes.js" as Logic

// The volume of each app (A11-41): one row a program from its streams, in the bar's Sound menu (PipeWire's nodes) and in Settings > Sound
// (`wpctl`'s text), only the ones that play.
TestCase {
    name: "AppVolumes"

    function stream(id, program, volume, muted) {
        return {id: id, program: program, volume: volume, muted: muted === true};
    }

    function test_oneRowAProgram() {
        const rows = Logic.rows([stream(1, "Firefox", 0.4, true), stream(2, "Musique", 1), stream(3, "Firefox", 0.7)], []);
        compare(rows, [{program: "Firefox", ids: [1, 3], volume: 0.7, muted: false}, {program: "Musique", ids: [2], volume: 1, muted: false}]);
        compare(Logic.rows([stream(1, "Firefox", 0.4, true), stream(3, "Firefox", 0.7, true)], [])[0].muted, true, "muted once every stream is");
        compare(Logic.rows([], ["Firefox"]), []);
        compare(Logic.rows([stream(1, "constructor", 0.4), stream(2, "__proto__", 0.5)], []).map(r => r.ids), [[1], [2]], "a program may have any name");
    }

    // The rows on screen keep their places: a program that starts comes last, one that ends closes up.
    function test_heldOrder() {
        const now = [stream(9, "Vidéos", 1), stream(1, "Firefox", 1), stream(2, "Musique", 1)];
        compare(Logic.rows(now, ["Firefox", "Appels", "Musique"]).map(r => r.program), ["Firefox", "Musique", "Vidéos"]);
    }

    // The session's own short sounds and a filter are no app.
    function test_shown() {
        verify(Logic.shown({"media.role": "Music"}) && Logic.shown({}) && Logic.shown(undefined));
        verify(!Logic.shown({"media.role": "Notification"}) && !Logic.shown({"media.role": "event"}) && !Logic.shown({"node.link-group": "echo-cancel-1"}));
    }

    readonly property string status: ["Audio", " ├─ Devices:", " │      47. Built-in Audio                      [alsa]", " ├─ Sinks:", " │  *   52. Built-in Audio Analog Stereo        [vol: 0.40]", " │",
        " └─ Streams:", "        60. Firefox                                                     ", "             62. output_FL       > Built-in:playback_FL   [active]",
        "             63. output_FR       > Built-in:playback_FR   [active]", "        70. Lecteur 2. Musique", "             71. output_FL      ", "        80. Appels",
        "             81. input_FL        < Micro:capture_FL       [active]", "        90. Firefox", "             91. output_FL       > Built-in:playback_FL   [active]", "",
        "Video", " └─ Streams:", "        95. Caméra", "             96. output_1", "", "Settings", " └─ Default Configured Devices:"].join("\n")

    function test_settingsStreams() {
        const s = System.parseStreams(status);
        compare(s, [{id: 60, name: "Firefox"}, {id: 70, name: "Lecteur 2. Musique"}, {id: 90, name: "Firefox"}], "the apps that play, not the one that listens, not a picture");
        compare(System.parseStreams(""), []);
        compare(System.streamQuery(60), ["wpctl", "get-volume", "60"]);
        compare(System.streamQuery(-1), null);
        compare(System.streamVolume("Volume: 0.40\n"), {volume: 0.4, muted: false});
        compare(System.streamVolume("Volume: 1.00 [MUTED]"), {volume: 1, muted: true});
        compare(System.streamVolume("Object '60' not found"), null);
        compare(System.appRows(s, {60: {volume: 0.4, muted: true}, 90: {volume: 0.6, muted: false}}), [{name: "Firefox", ids: [60, 90], volume: 0.6, muted: false}], "a level not read yet shows no row");
    }
}
