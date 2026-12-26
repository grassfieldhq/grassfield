import QtQuick
import QtTest
import Grassfield.Ui

// Input methods (ADR-0097, second audit A12-01): fcitx5's profile as Omarchy writes it, the names, and the request that removes one.
TestCase {
    name: "InputMethods"

    readonly property string profile: "[Groups/0]\n# Group Name\nName=Default\n# Layout\nDefault Layout=fr\n# Default Input Method\nDefaultIM=mozc\n\n[Groups/0/Items/0]\nName=keyboard-fr\nLayout=\n\n"
        + "[Groups/0/Items/1]\nName=mozc\nLayout=\n\n[Groups/0/Items/2]\nName=hangul\nLayout=us\n\n[GroupOrder]\n0=Default\n"

    function test_profile() {
        const p = InputMethods.parseProfile(profile);
        compare(p, {group: "Default", layout: "fr", items: [{id: "keyboard-fr", layout: ""}, {id: "mozc", layout: ""}, {id: "hangul", layout: "us"}]});
        compare(InputMethods.engines(p), ["mozc", "hangul"]);
        compare(InputMethods.direct(p), "keyboard-fr");
        compare(InputMethods.parseProfile(""), null);
        compare(InputMethods.parseProfile(undefined), null);
        compare(InputMethods.engines(null), []);
        compare(InputMethods.direct(null), "");
        // The group fcitx5 starts with, not the first of the file; a name it could not have written is passed over.
        const two = "[Groups/0]\nName=A\nDefault Layout=us\n[Groups/0/Items/0]\nName=keyboard-us\n[Groups/1]\nName=B\nDefault Layout=fr\n[Groups/1/Items/0]\nName=keyboard-fr\n[Groups/1/Items/1]\nName=x y;z\n[GroupOrder]\n0=B\n";
        compare(InputMethods.parseProfile(two), {group: "B", layout: "fr", items: [{id: "keyboard-fr", layout: ""}]});
    }

    function test_names() {
        compare(InputMethods.METHODS.map(m => m.id), ["mozc", "pinyin", "chewing", "cangjie5", "hangul"]);
        compare(InputMethods.name("mozc"), "Japanese (Mozc)");
        compare(InputMethods.name("anthy"), "anthy");
        compare(InputMethods.label("mozc", ""), "あ");
        compare(InputMethods.label("mozc", "ア"), "ア");
        compare(InputMethods.label("mozc", "a label too long"), "あ");
        compare(InputMethods.label("anthy", ""), "AN");
    }

    function test_remove() {
        const p = InputMethods.parseProfile(profile);
        compare(InputMethods.removeArgv(p, "mozc"), ["busctl", "--user", "call", "org.fcitx.Fcitx5", "/controller", "org.fcitx.Fcitx.Controller1",
            "SetInputMethodGroupInfo", "ssa(ss)", "Default", "fr", "2", "keyboard-fr", "", "hangul", "us"]);
        compare(InputMethods.removeArgv(p, "keyboard-fr"), null);
        compare(InputMethods.removeArgv(p, "pinyin"), null);
        compare(InputMethods.removeArgv(null, "mozc"), null);
        compare(InputMethods.SAVE_ARGV[InputMethods.SAVE_ARGV.length - 1], "Save");
    }
}
