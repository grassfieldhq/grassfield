pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Battery > Options…: a sheet over the Settings window. When the computer goes to sleep by itself, by its power source (the
// shell's idle module, shell/security/idle; owner decision Q-64 of 2026-12-24): on battery after a time without input
// (energy.batterySleepMinutes, 15 minutes by default, or never), on the power adapter only once the switch is off
// (energy.preventSleep). Wake for network access, Slightly dim the display on battery and Optimize video streaming have no
// counterpart here. Then (ADR-0048): Slow down apps you can't
// see while on battery (energy.slowHiddenApps, on by default; the shell's AppEnergy and grassfield-energy). The switches write
// at once; Done closes the sheet.
Sheet {
    id: root

    required property var store

    title: qsTr("Options")
    confirmText: qsTr("Done")
    showCancel: false

    // "After 15 minutes", "After 1 hour", as Lock Screen's delays. English's one is its own string, the others %n plurals.
    function afterMinutes(m: int): string {
        if (m >= 60 && m % 60 === 0)
            return m === 60 ? qsTr("After 1 hour") : qsTr("After %n hours", "", m / 60);
        return m === 1 ? qsTr("After 1 minute") : qsTr("After %n minutes", "", m);
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Column {
            spacing: Tokens.spacingMd

            SettingsGroup {
                footnote: qsTr("The display turns off and the session locks as set in Lock Screen. A video that plays, or an app that asks the system to stay awake, keeps the computer from sleeping.")

                SettingsRow {
                    title: qsTr("Sleep on battery")

                    ComboBox {
                        id: batterySleep
                        // A time set by hand in the file is one of the choices too.
                        readonly property int minutes: root.store.value("energy.batterySleepMinutes")
                        inline: true
                        accessibleName: qsTr("Sleep on battery")
                        model: [5, 10, 15, 30, 60, 120].concat([5, 10, 15, 30, 60, 120, 0].indexOf(batterySleep.minutes) < 0 ? [batterySleep.minutes] : []).sort((a, b) => a - b)
                            .map(m => ({id: String(m), text: root.afterMinutes(m)}))
                            .concat([{id: "0", text: qsTr("Never")}])
                        value: String(batterySleep.minutes)
                        onPicked: id => root.store.set("energy.batterySleepMinutes", parseInt(id, 10))
                    }
                }

                SettingsRow {
                    title: qsTr("Prevent automatic sleeping on power adapter when the display is off")
                    Toggle {
                        accessibleName: qsTr("Prevent automatic sleeping on power adapter when the display is off")
                        checked: root.store.value("energy.preventSleep")
                        onToggled: c => root.store.set("energy.preventSleep", c)
                    }
                }
            }

            SettingsGroup {
                SettingsRow {
                    title: qsTr("Slow down apps you can’t see while on battery")
                    subtitle: qsTr("Apps whose windows are covered, minimized or on another desktop get less processor and disk time. The app you are using, and apps that play sound, record, set an alarm or are still working, keep their full speed. Nothing is slowed down on the power adapter.")

                    Toggle {
                        accessibleName: qsTr("Slow down apps you can’t see while on battery")
                        checked: root.store.value("energy.slowHiddenApps") === true
                        onToggled: c => root.store.set("energy.slowHiddenApps", c)
                    }
                }
            }
        }
    }
}
