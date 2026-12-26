// The Settings portal backend (apps/portal-settings, ADR-0035 D-8): the values it publishes for the Grassfield settings, the
// namespace filter of ReadAll, and the backend object itself on a scratch settings file (no bus): what it answers, and which
// SettingChanged signals a change of the file or of the clock brings.
#include "libadwaitasheet.h"
#include "portalvalues.h"
#include "settingsbackend.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QSaveFile>
#include <QTemporaryDir>

#include <gtest/gtest.h>

#include <atomic>
#include <functional>
#include <future>
#include <memory>
#include <string>
#include <vector>

#include <sys/stat.h>
#include <unistd.h>

using namespace grassfield::portal;

namespace {

QJsonObject json(const char *text)
{
    return QJsonDocument::fromJson(QByteArray(text)).object();
}

const QTime kNoon(12, 0);
const QTime kNight(21, 0);

void ensureApp()
{
    static int argc = 1;
    static char name[] = "portal-settings-unit-tests";
    static char *argv[] = {name, nullptr};
    // One application for the whole test process, kept until it exits.
    static QCoreApplication *app = QCoreApplication::instance() ? nullptr : new QCoreApplication(argc, argv);
    Q_UNUSED(app);
}

// Runs the event loop until `done` or `ms` elapse.
template<typename F>
bool spin(F done, int ms = 3000)
{
    QElapsedTimer timer;
    timer.start();
    while (!done() && timer.elapsed() < ms)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    return done();
}

void writeAtomically(const QString &path, const QByteArray &text)
{
    QSaveFile file(path);
    ASSERT_TRUE(file.open(QIODevice::WriteOnly));
    file.write(text);
    ASSERT_TRUE(file.commit());
}

} // namespace

TEST(PortalValues, TheSchemaDefaultsWhenTheFileSaysNothing)
{
    const Input in = readInput(QJsonObject());
    EXPECT_EQ(in.appearance, QStringLiteral("dark"));
    EXPECT_EQ(in.accent, QStringLiteral("multicolor"));
    EXPECT_FALSE(in.increaseContrast);
    EXPECT_FALSE(in.reduceMotion);
    // Wrong types keep the defaults too, as the shell reads them.
    const Input odd = readInput(json(R"({"appearance": 3, "accent": "blue", "accessibility": {"reduceMotion": "yes"}})"));
    EXPECT_EQ(odd.appearance, QStringLiteral("dark"));
    EXPECT_EQ(odd.accent, QStringLiteral("multicolor"));
    EXPECT_FALSE(odd.reduceMotion);
}

TEST(PortalValues, AppearanceAndTheAutoSchedule)
{
    EXPECT_EQ(values(readInput(json(R"({"appearance": "light"})")), kNight).colorScheme(), 2u);
    EXPECT_EQ(values(readInput(json(R"({"appearance": "dark"})")), kNoon).colorScheme(), 1u);
    EXPECT_EQ(values(readInput(json(R"({"appearance": "auto"})")), kNoon).colorScheme(), 2u);
    EXPECT_EQ(values(readInput(json(R"({"appearance": "auto"})")), kNight).colorScheme(), 1u);
    EXPECT_EQ(values(readInput(json(R"({"appearance": "auto"})")), QTime(6, 59)).colorScheme(), 1u);
    EXPECT_EQ(values(readInput(json(R"({"appearance": "auto"})")), QTime(7, 0)).colorScheme(), 2u);
}

TEST(PortalValues, TheAccentOfEachAppearanceFromTheTokens)
{
    const Values light = values(readInput(json(R"({"appearance": "light", "accent": {"color": "blue"}})")), kNoon);
    EXPECT_EQ(light.accentRgb, 0x1F5FCCu);
    EXPECT_DOUBLE_EQ(light.red(), 0x1F / 255.0);
    EXPECT_DOUBLE_EQ(light.blue(), 0xCC / 255.0);
    const Values dark = values(readInput(json(R"({"appearance": "dark", "accent": {"color": "blue"}})")), kNoon);
    // Moved by gate D1a in lot 1 of ADR-0068 (was 0x5AA2FF, 6.0 from a reference colour; docs/design-system.md § 14).
    EXPECT_EQ(dark.accentRgb, 0x709FFDu);
    // multicolor is the Grassfield green of each appearance (palette v2, cahier des charges R-5.2, lot 1 of ADR-0068: was
    // 0x195E3F and 0x4FB36B); an unknown name reads as multicolor.
    EXPECT_EQ(values(readInput(json(R"({"appearance": "light"})")), kNoon).accentRgb, 0x27723Fu);
    EXPECT_EQ(values(readInput(json(R"({"appearance": "dark"})")), kNoon).accentRgb, 0x52AE71u);
    const Values unknown = values(readInput(json(R"({"accent": {"color": "teal"}})")), kNoon);
    EXPECT_EQ(unknown.accentName, QStringLiteral("multicolor"));
    // Every accent of Accent.js has a theme name, in both appearances, with and without Increase Contrast.
    int names = 0;
    for (const auto &accent : tokens::kAccents) {
        for (const bool hc : {false, true}) {
            for (const char *appearance : {"light", "dark"}) {
                ++names;
                const Values v = values(readInput(QJsonObject{
                                            {QStringLiteral("appearance"), QLatin1String(appearance)},
                                            {QStringLiteral("accent"), QJsonObject{{QStringLiteral("color"), QLatin1String(accent.name)}}},
                                            {QStringLiteral("accessibility"), QJsonObject{{QStringLiteral("increaseContrast"), hc}}}}),
                                        kNoon);
                EXPECT_EQ(v.gtkTheme(), QStringLiteral("Grassfield-%1%2%3")
                                            .arg(QLatin1String(accent.name), hc ? QStringLiteral("-hc") : QString(),
                                                 v.dark ? QStringLiteral("-dark") : QString()));
            }
        }
    }
    EXPECT_EQ(names, 36);
}

TEST(PortalValues, GtkThemeColourSchemeAndAnimations)
{
    const Values v = values(readInput(json(R"({"appearance": "light", "accent": {"color": "graphite"},
                                               "accessibility": {"increaseContrast": true, "reduceMotion": true}})")), kNoon);
    EXPECT_EQ(v.gtkTheme(), QStringLiteral("Grassfield-graphite-hc"));
    EXPECT_EQ(v.gnomeColorScheme(), QStringLiteral("prefer-light"));
    const SettingsMap map = SettingsBackend::toMap(v);
    EXPECT_EQ(map.value(QStringLiteral("org.freedesktop.appearance")).value(QStringLiteral("contrast")).toUInt(), 1u);
    EXPECT_EQ(map.value(QStringLiteral("org.freedesktop.appearance")).value(QStringLiteral("reduced-motion")).toUInt(), 1u);
    EXPECT_FALSE(map.value(QStringLiteral("org.gnome.desktop.interface")).value(QStringLiteral("enable-animations")).toBool());
    const auto accent = map.value(QStringLiteral("org.freedesktop.appearance")).value(QStringLiteral("accent-color")).value<AccentColor>();
    EXPECT_DOUBLE_EQ(accent.green, 0x61 / 255.0);
}

// The side of the window controls (cahier des charges R-4.1.5, R-4.1.6; the UI audit of 2026-12-09, section 9): GTK 3, GTK 4,
// libadwaita and the browsers take org.gnome.desktop.wm.preferences button-layout, in the capsule's own order on either side.
TEST(PortalValues, TheControlsSideBecomesTheButtonLayout)
{
    const auto layout = [](const char *text) {
        return SettingsBackend::toMap(values(readInput(json(text)), kNoon))
            .value(QStringLiteral("org.gnome.desktop.wm.preferences"))
            .value(QStringLiteral("button-layout"));
    };
    EXPECT_EQ(layout("{}").toString(), QStringLiteral("close,minimize,maximize:"));
    EXPECT_EQ(layout(R"({"windows": {"controlsSide": "left"}})").toString(), QStringLiteral("close,minimize,maximize:"));
    EXPECT_EQ(layout(R"({"windows": {"controlsSide": "right"}})").toString(), QStringLiteral(":close,minimize,maximize"));
    // A wrong value or type keeps the default side, as the shell reads it.
    EXPECT_EQ(layout(R"({"windows": {"controlsSide": "top"}})").toString(), QStringLiteral("close,minimize,maximize:"));
    EXPECT_EQ(layout(R"({"windows": {"controlsSide": 1}})").toString(), QStringLiteral("close,minimize,maximize:"));
    EXPECT_EQ(layout("{}").typeId(), QMetaType::QString);
    // The side is part of the values: a change of it alone is a change.
    EXPECT_FALSE(values(readInput(json(R"({"windows": {"controlsSide": "right"}})")), kNoon) == values(readInput(json("{}")), kNoon));
}

// A8-14: the time between the two clicks of a double click (pointer.doubleClickMs), an int32 as GNOME's own setting is, within the
// schema's range; what is not a number is the default.
TEST(PortalValues, TheDoubleClickTimeReachesTheApps)
{
    const auto ms = [](const char *text) {
        return SettingsBackend::toMap(values(readInput(json(text)), kNoon)).value(QStringLiteral("org.gnome.desktop.peripherals.mouse")).value(QStringLiteral("double-click"));
    };
    EXPECT_EQ(ms("{}").toInt(), 400);
    EXPECT_EQ(ms("{}").typeId(), QMetaType::Int);
    EXPECT_EQ(ms(R"({"pointer": {"doubleClickMs": 900}})").toInt(), 900);
    EXPECT_EQ(ms(R"({"pointer": {"doubleClickMs": 10}})").toInt(), 200);
    EXPECT_EQ(ms(R"({"pointer": {"doubleClickMs": 90000}})").toInt(), 1500);
    EXPECT_EQ(ms(R"({"pointer": {"doubleClickMs": "slow"}})").toInt(), 400);
    EXPECT_FALSE(values(readInput(json(R"({"pointer": {"doubleClickMs": 900}})")), kNoon) == values(readInput(json("{}")), kNoon));
}

// Text Size (accessibility.textSize, 1 to 1.3; the UI audit of 2026-12-09, section 10.5): org.gnome.desktop.interface
// text-scaling-factor, a double, kept within the schema's range.
TEST(PortalValues, TextSizeBecomesTheTextScalingFactor)
{
    const auto factor = [](const char *text) {
        return SettingsBackend::toMap(values(readInput(json(text)), kNoon))
            .value(QStringLiteral("org.gnome.desktop.interface"))
            .value(QStringLiteral("text-scaling-factor"));
    };
    EXPECT_EQ(factor("{}").typeId(), QMetaType::Double);
    EXPECT_DOUBLE_EQ(factor("{}").toDouble(), 1.0);
    EXPECT_DOUBLE_EQ(factor(R"({"accessibility": {"textSize": 1.15}})").toDouble(), 1.15);
    EXPECT_DOUBLE_EQ(factor(R"({"accessibility": {"textSize": 1.3}})").toDouble(), 1.3);
    EXPECT_DOUBLE_EQ(factor(R"({"accessibility": {"textSize": 4}})").toDouble(), 1.3);
    EXPECT_DOUBLE_EQ(factor(R"({"accessibility": {"textSize": 0.5}})").toDouble(), 1.0);
    EXPECT_DOUBLE_EQ(factor(R"({"accessibility": {"textSize": "big"}})").toDouble(), 1.0);
    EXPECT_FALSE(values(readInput(json(R"({"accessibility": {"textSize": 1.2}})")), kNoon) == values(readInput(json("{}")), kNoon));
}

// The libadwaita sheet (owner decision Q-26): a link in the unit's runtime directory to the sheet of the accent, replaced
// whole when the accent changes, never over a file that is not a link.
TEST(LibadwaitaSheet, TheLinkFollowsTheAccent)
{
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    const QString link = dir.path() + QStringLiteral("/gtk.css");
    EXPECT_TRUE(placeLibadwaitaSheet(dir.path(), QStringLiteral("multicolor")));
    EXPECT_EQ(QFile::symLinkTarget(link), QStringLiteral("/usr/share/themes/Grassfield-multicolor/gtk-4.0/libadwaita.css"));
    EXPECT_TRUE(placeLibadwaitaSheet(dir.path(), QStringLiteral("multicolor")));
    EXPECT_TRUE(placeLibadwaitaSheet(dir.path(), QStringLiteral("blue")));
    EXPECT_EQ(QFile::symLinkTarget(link), QStringLiteral("/usr/share/themes/Grassfield-blue/gtk-4.0/libadwaita.css"));
    EXPECT_FALSE(QFile::exists(dir.path() + QStringLiteral("/.gtk.css.new")));
    // Refused: a relative or missing directory, a name with a slash, a gtk.css that is a file.
    EXPECT_FALSE(placeLibadwaitaSheet(QStringLiteral("relative"), QStringLiteral("blue")));
    EXPECT_FALSE(placeLibadwaitaSheet(dir.path() + QStringLiteral("/missing"), QStringLiteral("blue")));
    EXPECT_FALSE(placeLibadwaitaSheet(dir.path(), QStringLiteral("../x")));
    QTemporaryDir other;
    QFile mine(other.path() + QStringLiteral("/gtk.css"));
    ASSERT_TRUE(mine.open(QIODevice::WriteOnly));
    mine.write("mine");
    mine.close();
    EXPECT_FALSE(placeLibadwaitaSheet(other.path(), QStringLiteral("blue")));
    ASSERT_TRUE(mine.open(QIODevice::ReadOnly));
    EXPECT_EQ(mine.readAll(), QByteArray("mine"));
}

// The backend calls `applied` once with the file's values when it starts, then at each change (main.cpp points the sheet).
TEST(SettingsBackend, AppliedOnceAtStartThenAtEachChange)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    const QString file = dir.path() + QStringLiteral("/grassfield.json");
    writeAtomically(file, R"({"accent": {"color": "pink"}})");
    std::vector<QString> seen;
    SettingsBackend::Options options;
    options.configFile = file;
    options.clock = [] { return kNoon; };
    options.applied = [&seen](const Values &v) { seen.push_back(v.accentName); };
    SettingsBackend backend(options);
    ASSERT_EQ(seen.size(), 1u);
    EXPECT_EQ(seen.front(), QStringLiteral("pink"));
    writeAtomically(file, R"({"accent": {"color": "purple"}, "windows": {"controlsSide": "right"}})");
    EXPECT_TRUE(spin([&] { return seen.size() == 2; }));
    EXPECT_EQ(seen.back(), QStringLiteral("purple"));
    EXPECT_EQ(backend.Read(QStringLiteral("org.gnome.desktop.wm.preferences"), QStringLiteral("button-layout")).variant().toString(),
              QStringLiteral(":close,minimize,maximize"));
}

// The pointer for GTK 3 and Flatpak apps (UI audit 2026-12-10, sections 10.3 and 10.5): the size as the shell reads it, the
// theme as the shell asks the compositor for it (PointerSize.fromStored, PointerColors.themeFor; tst_pointercolors.qml).
TEST(PortalValues, ThePointerSizeAsTheShellReadsIt)
{
    EXPECT_EQ(values(readInput(QJsonObject()), kNoon).cursorSize, 24);
    EXPECT_EQ(values(readInput(json(R"({"pointer": {"size": 48}})")), kNoon).cursorSize, 48);
    // The vectors of tests/fixtures/settings-vectors.json: clamped, rounded, a string is the default.
    EXPECT_EQ(values(readInput(json(R"({"pointer": {"size": 200}})")), kNoon).cursorSize, 96);
    EXPECT_EQ(values(readInput(json(R"({"pointer": {"size": 20}})")), kNoon).cursorSize, 24);
    EXPECT_EQ(values(readInput(json(R"({"pointer": {"size": 51.5}})")), kNoon).cursorSize, 52);
    EXPECT_EQ(values(readInput(json(R"({"pointer": {"size": "64"}})")), kNoon).cursorSize, 24);
    EXPECT_EQ(values(readInput(json(R"({"pointer": {"size": true}})")), kNoon).cursorSize, 24);
    EXPECT_EQ(values(readInput(json(R"({"pointer": 5})")), kNoon).cursorSize, 24);
    const SettingsMap map = SettingsBackend::toMap(values(readInput(json(R"({"pointer": {"size": 32}})")), kNoon));
    const QVariant size = map.value(QStringLiteral("org.gnome.desktop.interface")).value(QStringLiteral("cursor-size"));
    // GSettings' cursor-size is an int32 ("i" on the bus).
    EXPECT_EQ(size.metaType().id(), QMetaType::Int);
    EXPECT_EQ(size.toInt(), 32);
}

TEST(PortalValues, ThePointerThemeAsTheShellAsksForIt)
{
    const auto theme = [](const char *text, const QString &stamp) { return values(readInput(json(text)), kNoon, stamp).cursorTheme; };
    EXPECT_EQ(theme("{}", QString()), QStringLiteral("grassfield-cursors"));
    // Custom colours: the custom theme only once the theme on disk is the one of these colours.
    EXPECT_EQ(theme(R"({"pointer": {"outlineColor": "#FFFF00", "fillColor": "#ff0000"}})", QString()), QStringLiteral("grassfield-cursors"));
    EXPECT_EQ(theme(R"({"pointer": {"outlineColor": "#FFFF00", "fillColor": "#ff0000"}})", QStringLiteral("#ffff00|#00ff00")),
              QStringLiteral("grassfield-cursors"));
    EXPECT_EQ(theme(R"({"pointer": {"outlineColor": "#FFFF00", "fillColor": "#ff0000"}})", QStringLiteral("#ffff00|#ff0000")),
              QStringLiteral("grassfield-cursors-custom"));
    // A stamp left on disk is nothing for the default colours; a colour that is not #rrggbb is its default.
    EXPECT_EQ(theme("{}", QStringLiteral("#ffff00|#ff0000")), QStringLiteral("grassfield-cursors"));
    EXPECT_EQ(theme(R"({"pointer": {"outlineColor": "yellow", "fillColor": "#000000"}})", QStringLiteral("#ffff00|#000000")),
              QStringLiteral("grassfield-cursors"));
    // Reduce Motion: the still twin of either.
    EXPECT_EQ(theme(R"({"accessibility": {"reduceMotion": true}})", QString()), QStringLiteral("grassfield-cursors-still"));
    EXPECT_EQ(theme(R"({"accessibility": {"reduceMotion": true}, "pointer": {"outlineColor": "#ffff00", "fillColor": "#ff0000"}})",
                    QStringLiteral("#ffff00|#ff0000")),
              QStringLiteral("grassfield-cursors-custom-still"));
    const SettingsMap map = SettingsBackend::toMap(values(readInput(QJsonObject()), kNoon));
    EXPECT_EQ(map.value(QStringLiteral("org.gnome.desktop.interface")).value(QStringLiteral("cursor-theme")).toString(),
              QStringLiteral("grassfield-cursors"));
}

TEST(PortalValues, TheCustomThemeCountsWithItsStillTwin)
{
    EXPECT_EQ(pointer::stampKey("#ffff00 #ff0000\n", "#ffff00 #ff0000\n"), QStringLiteral("#ffff00|#ff0000"));
    EXPECT_EQ(pointer::stampKey("#FFFF00 #FF0000", "#FFFF00 #FF0000"), QStringLiteral("#ffff00|#ff0000"));
    EXPECT_EQ(pointer::stampKey("#ffff00 #ff0000\n", ""), QString());
    EXPECT_EQ(pointer::stampKey("#ffff00 #ff0000\n", "#ffff00 #00ff00\n"), QString());
    EXPECT_EQ(pointer::stampKey("#ffffff #000000\n", "#ffffff #000000\n"), QString());
    EXPECT_EQ(pointer::stampKey("garbage", "garbage"), QString());
    // On disk: both stamps, then the twin missing, then a stamp that is a directory (never read).
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    ASSERT_TRUE(QDir(dir.path()).mkpath(QStringLiteral("grassfield-cursors-custom")));
    ASSERT_TRUE(QDir(dir.path()).mkpath(QStringLiteral("grassfield-cursors-custom-still")));
    writeAtomically(dir.path() + QStringLiteral("/grassfield-cursors-custom/colors"), "#aa0000 #0000aa\n");
    writeAtomically(dir.path() + QStringLiteral("/grassfield-cursors-custom-still/colors"), "#aa0000 #0000aa\n");
    EXPECT_EQ(readCursorStamp(dir.path()), QStringLiteral("#aa0000|#0000aa"));
    ASSERT_TRUE(QFile::remove(dir.path() + QStringLiteral("/grassfield-cursors-custom-still/colors")));
    EXPECT_EQ(readCursorStamp(dir.path()), QString());
    ASSERT_TRUE(QDir(dir.path()).mkpath(QStringLiteral("grassfield-cursors-custom-still/colors")));
    EXPECT_EQ(readCursorStamp(dir.path()), QString());
    EXPECT_EQ(readCursorStamp(QString()), QString());
}

TEST(PortalValues, ReadAllNamespaceFilter)
{
    const QString appearance = QStringLiteral("org.freedesktop.appearance");
    EXPECT_TRUE(namespaceMatches({}, appearance));
    EXPECT_TRUE(namespaceMatches({QString()}, appearance));
    EXPECT_TRUE(namespaceMatches({appearance}, appearance));
    EXPECT_TRUE(namespaceMatches({QStringLiteral("org.freedesktop.*")}, appearance));
    EXPECT_FALSE(namespaceMatches({QStringLiteral("org.gnome.*")}, appearance));
    EXPECT_FALSE(namespaceMatches({QStringLiteral("org.freedesktop.appearance.x")}, appearance));
}

TEST(SettingsBackend, AnswersFromTheFileAndSignalsOnlyWhatChanged)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    const QString file = dir.path() + QStringLiteral("/grassfield.json");
    writeAtomically(file, R"({"appearance": "light", "accent": {"color": "pink"}})");
    SettingsBackend::Options options;
    options.configFile = file;
    options.clock = [] { return kNoon; };
    SettingsBackend backend(options);

    EXPECT_EQ(backend.ReadAll({}).size(), 4);
    EXPECT_EQ(backend.ReadAll({QStringLiteral("org.gnome.*")}).keys(),
              (QStringList{QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("org.gnome.desktop.peripherals.mouse"), QStringLiteral("org.gnome.desktop.wm.preferences")}));
    EXPECT_EQ(backend.ReadAll({QStringLiteral("org.gnome.desktop.interface")}).keys(), QStringList{QStringLiteral("org.gnome.desktop.interface")});
    EXPECT_EQ(backend.Read(QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("gtk-theme")).variant().toString(),
              QStringLiteral("Grassfield-pink"));
    // A key it does not own: no value (on the bus, the NotFound error that sends the frontend to the next backend).
    EXPECT_FALSE(backend.Read(QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("font-name")).variant().isValid());

    QStringList changed;
    QObject::connect(&backend, &SettingsBackend::SettingChanged, [&](const QString &ns, const QString &key, const QDBusVariant &) {
        changed << ns + QLatin1Char(' ') + key;
    });
    // The accent changes: the accent colour and the GTK theme, nothing else.
    writeAtomically(file, R"({"appearance": "light", "accent": {"color": "orange"}})");
    ASSERT_TRUE(spin([&] { return changed.size() >= 2; })) << changed.join(QLatin1Char(',')).toStdString();
    spin([] { return false; }, 200);
    changed.sort();
    EXPECT_EQ(changed, (QStringList{QStringLiteral("org.freedesktop.appearance accent-color"),
                                    QStringLiteral("org.gnome.desktop.interface gtk-theme")}));
    // Reduce Motion: the two motion keys and the pointer's still twin; after an atomic replace the file is still watched.
    changed.clear();
    writeAtomically(file, R"({"appearance": "light", "accent": {"color": "orange"}, "accessibility": {"reduceMotion": true}})");
    ASSERT_TRUE(spin([&] { return changed.size() >= 3; }));
    changed.sort();
    EXPECT_EQ(changed, (QStringList{QStringLiteral("org.freedesktop.appearance reduced-motion"),
                                    QStringLiteral("org.gnome.desktop.interface cursor-theme"),
                                    QStringLiteral("org.gnome.desktop.interface enable-animations")}));
    // Increase Contrast: the contrast key and the GTK theme, which becomes the accent's -hc variant.
    changed.clear();
    writeAtomically(file, R"({"appearance": "light", "accent": {"color": "orange"},
                              "accessibility": {"reduceMotion": true, "increaseContrast": true}})");
    ASSERT_TRUE(spin([&] { return changed.size() >= 2; }));
    spin([] { return false; }, 200);
    changed.sort();
    EXPECT_EQ(changed, (QStringList{QStringLiteral("org.freedesktop.appearance contrast"),
                                    QStringLiteral("org.gnome.desktop.interface gtk-theme")}));
    EXPECT_EQ(backend.Read(QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("gtk-theme")).variant().toString(),
              QStringLiteral("Grassfield-orange-hc"));
    // A file that is not JSON keeps the last good settings (ADR-0020 §2: a hand edit with a typo changes nothing).
    changed.clear();
    writeAtomically(file, "{not json");
    spin([] { return false; }, 300);
    EXPECT_TRUE(changed.isEmpty()) << changed.join(QLatin1Char(',')).toStdString();
    EXPECT_EQ(backend.Read(QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("gtk-theme")).variant().toString(),
              QStringLiteral("Grassfield-orange-hc"));
    // An empty object reads as the defaults (dark, multicolor): every key that differs from them changes.
    writeAtomically(file, "{}");
    ASSERT_TRUE(spin([&] { return changed.contains(QStringLiteral("org.freedesktop.appearance color-scheme")); }));
    EXPECT_EQ(backend.Read(QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("gtk-theme")).variant().toString(),
              QStringLiteral("Grassfield-multicolor-dark"));
    // Written again with the same values: no signal.
    spin([] { return false; }, 200);
    changed.clear();
    writeAtomically(file, R"({"version": 1})");
    spin([] { return false; }, 300);
    EXPECT_TRUE(changed.isEmpty()) << changed.join(QLatin1Char(',')).toStdString();
}

// The pointer follows the file and the theme on disk: a new size or a theme that lands is signalled, nothing else.
TEST(SettingsBackend, ThePointerFollowsTheFileAndTheThemeOnDisk)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    const QString file = dir.path() + QStringLiteral("/grassfield.json");
    const QString icons = dir.path() + QStringLiteral("/icons");
    writeAtomically(file, R"({"pointer": {"size": 24, "outlineColor": "#aa0000", "fillColor": "#0000aa"}})");
    SettingsBackend::Options options;
    options.configFile = file;
    options.clock = [] { return kNoon; };
    options.cursorIconsDir = icons;
    SettingsBackend backend(options);
    const QString ns = QStringLiteral("org.gnome.desktop.interface");
    // The custom colours are not built yet: the packaged theme.
    EXPECT_EQ(backend.Read(ns, QStringLiteral("cursor-theme")).variant().toString(), QStringLiteral("grassfield-cursors"));
    EXPECT_EQ(backend.Read(ns, QStringLiteral("cursor-size")).variant().toInt(), 24);
    QStringList changed;
    QObject::connect(&backend, &SettingsBackend::SettingChanged, [&](const QString &n, const QString &key, const QDBusVariant &) {
        changed << n + QLatin1Char(' ') + key;
    });
    writeAtomically(file, R"({"pointer": {"size": 48, "outlineColor": "#aa0000", "fillColor": "#0000aa"}})");
    ASSERT_TRUE(spin([&] { return !changed.isEmpty(); }));
    spin([] { return false; }, 200);
    EXPECT_EQ(changed, QStringList{ns + QStringLiteral(" cursor-size")});
    EXPECT_EQ(backend.Read(ns, QStringLiteral("cursor-size")).variant().toInt(), 48);
    // The build lands (the theme and its twin), then the shell writes pointer-theme.json next to grassfield.json.
    changed.clear();
    ASSERT_TRUE(QDir(icons).mkpath(QStringLiteral("grassfield-cursors-custom-still")));
    ASSERT_TRUE(QDir(icons).mkpath(QStringLiteral("grassfield-cursors-custom")));
    writeAtomically(icons + QStringLiteral("/grassfield-cursors-custom-still/colors"), "#aa0000 #0000aa\n");
    writeAtomically(icons + QStringLiteral("/grassfield-cursors-custom/colors"), "#aa0000 #0000aa\n");
    writeAtomically(dir.path() + QStringLiteral("/pointer-theme.json"), R"({"state": "ready"})");
    ASSERT_TRUE(spin([&] { return !changed.isEmpty(); })) << "no signal for the theme that landed";
    spin([] { return false; }, 200);
    EXPECT_EQ(changed, QStringList{ns + QStringLiteral(" cursor-theme")});
    EXPECT_EQ(backend.Read(ns, QStringLiteral("cursor-theme")).variant().toString(), QStringLiteral("grassfield-cursors-custom"));
}

// ADR-0020 §2: the file is never read without a bound. A FIFO, a device behind a symlink, a directory, a file over 1 MiB and
// an unreadable file are never read and keep the last good settings; a FIFO at start reads as the defaults, at once.
TEST(SettingsBackend, NeverReadsWithoutABound)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    const QString file = dir.path() + QStringLiteral("/grassfield.json");
    const QByteArray native = QFile::encodeName(file);
    ASSERT_EQ(::mkfifo(native.constData(), 0600), 0);
    SettingsBackend::Options options;
    options.configFile = file;
    options.clock = [] { return kNoon; };
    QElapsedTimer started;
    started.start();
    SettingsBackend backend(options); // would block for ever on a FIFO opened for a plain read
    EXPECT_LT(started.elapsed(), 1000);
    const auto theme = [&] {
        return backend.Read(QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("gtk-theme")).variant().toString();
    };
    EXPECT_EQ(theme(), QStringLiteral("Grassfield-multicolor-dark"));

    // Each case is made next to the file and renamed over it (QSaveFile does not replace a FIFO).
    const auto replaceWith = [&](const std::function<bool(const QByteArray &)> &make) {
        const QByteArray next = QFile::encodeName(dir.path() + QStringLiteral("/next"));
        ::unlink(next.constData());
        ASSERT_TRUE(make(next));
        ASSERT_EQ(::rename(next.constData(), native.constData()), 0);
    };
    const auto regular = [](const QByteArray &text) {
        return [text](const QByteArray &p) {
            QFile f(QFile::decodeName(p));
            return f.open(QIODevice::WriteOnly) && f.write(text) == text.size();
        };
    };
    replaceWith(regular(R"({"appearance": "light", "accent": {"color": "green"}})"));
    ASSERT_TRUE(spin([&] { return theme() == QStringLiteral("Grassfield-green"); })) << theme().toStdString();

    QStringList changed;
    QObject::connect(&backend, &SettingsBackend::SettingChanged, [&](const QString &ns, const QString &key, const QDBusVariant &) {
        changed << ns + QLatin1Char(' ') + key;
    });
    struct Case {
        const char *what;
        std::function<bool(const QByteArray &)> make;
    };
    const QByteArray big = QByteArray("{\"appearance\": \"dark\"}") + QByteArray(qsizetype(1024) * 1024, ' ');
    const std::vector<Case> cases = {
        {"a FIFO", [](const QByteArray &p) { return ::mkfifo(p.constData(), 0600) == 0; }},
        {"a symlink to /dev/zero", [](const QByteArray &p) { return ::symlink("/dev/zero", p.constData()) == 0; }},
        {"a file over 1 MiB", regular(big)},
        {"an unreadable file", [&](const QByteArray &p) {
             return regular(R"({"appearance": "dark"})")(p) && QFile::setPermissions(QFile::decodeName(p), {});
         }},
    };
    for (const Case &c : cases) {
        if (std::string(c.what) == "an unreadable file" && ::geteuid() == 0)
            continue; // root reads it anyway
        changed.clear();
        replaceWith(c.make);
        spin([] { return false; }, 300);
        EXPECT_TRUE(changed.isEmpty()) << c.what << ": " << changed.join(QLatin1Char(',')).toStdString();
        EXPECT_EQ(theme(), QStringLiteral("Grassfield-green")) << c.what;
    }
    ::unlink(native.constData());
    // A directory in its place: the same.
    ASSERT_EQ(::mkdir(native.constData(), 0700), 0);
    spin([] { return false; }, 300);
    EXPECT_EQ(theme(), QStringLiteral("Grassfield-green"));
    ASSERT_EQ(::rmdir(native.constData()), 0);
    // A good file again: read at once.
    replaceWith(regular(R"({"appearance": "light", "accent": {"color": "red"}})"));
    ASSERT_TRUE(spin([&] { return theme() == QStringLiteral("Grassfield-red"); })) << theme().toStdString();
}

TEST(SettingsBackend, AutoFollowsTheClock)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    const QString file = dir.path() + QStringLiteral("/grassfield.json");
    writeAtomically(file, R"({"appearance": "auto"})");
    QTime now = kNoon;
    SettingsBackend::Options options;
    options.configFile = file;
    options.recheckMs = 30;
    options.clock = [&now] { return now; };
    SettingsBackend backend(options);
    EXPECT_EQ(backend.Read(QStringLiteral("org.freedesktop.appearance"), QStringLiteral("color-scheme")).variant().toUInt(), 2u);
    QStringList changed;
    QObject::connect(&backend, &SettingsBackend::SettingChanged, [&](const QString &ns, const QString &key, const QDBusVariant &) {
        changed << ns + QLatin1Char(' ') + key;
    });
    now = kNight;
    ASSERT_TRUE(spin([&] { return changed.contains(QStringLiteral("org.freedesktop.appearance color-scheme")); }));
    EXPECT_EQ(backend.Read(QStringLiteral("org.freedesktop.appearance"), QStringLiteral("color-scheme")).variant().toUInt(), 1u);
    EXPECT_TRUE(changed.contains(QStringLiteral("org.gnome.desktop.interface gtk-theme")));
}

TEST(SettingsBackend, NoFileMeansTheDefaults)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    SettingsBackend::Options options;
    options.configFile = dir.path() + QStringLiteral("/missing/grassfield.json");
    options.clock = [] { return kNoon; };
    SettingsBackend backend(options);
    EXPECT_EQ(backend.Read(QStringLiteral("org.freedesktop.appearance"), QStringLiteral("color-scheme")).variant().toUInt(), 1u);
    EXPECT_FALSE(QFileInfo::exists(dir.path() + QStringLiteral("/missing"))); // never created
    // The directory and the file appear later (a first login): read at once, not at the next minute's recheck.
    ASSERT_TRUE(QDir(dir.path()).mkdir(QStringLiteral("missing")));
    writeAtomically(options.configFile, R"({"appearance": "light"})");
    EXPECT_TRUE(spin([&] {
        return backend.Read(QStringLiteral("org.freedesktop.appearance"), QStringLiteral("color-scheme")).variant().toUInt() == 2u;
    }, 1000));
    // Then the file itself is watched again.
    writeAtomically(options.configFile, R"({"appearance": "dark"})");
    EXPECT_TRUE(spin([&] {
        return backend.Read(QStringLiteral("org.freedesktop.appearance"), QStringLiteral("color-scheme")).variant().toUInt() == 1u;
    }, 1000));
}

TEST(SettingsBackend, AnnouncesEveryValueOnce)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    const QString file = dir.path() + QStringLiteral("/grassfield.json");
    writeAtomically(file, R"({"appearance": "light", "accent": {"color": "red"}})");
    SettingsBackend::Options options;
    options.configFile = file;
    options.clock = [] { return kNoon; };
    SettingsBackend backend(options);
    QMap<QString, QVariant> announced;
    int count = 0;
    QObject::connect(&backend, &SettingsBackend::SettingChanged, [&](const QString &ns, const QString &key, const QDBusVariant &value) {
        ++count;
        announced.insert(ns + QLatin1Char(' ') + key, value.variant());
    });
    backend.announceAll();
    // Four of org.freedesktop.appearance, six of org.gnome.desktop.interface (text-scaling-factor since the UI audit of
    // 2026-12-09, the pointer's theme and size since 2026-12-10), button-layout of org.gnome.desktop.wm.preferences,
    // double-click of org.gnome.desktop.peripherals.mouse.
    EXPECT_EQ(count, 12);
    EXPECT_EQ(announced.size(), 12);
    EXPECT_EQ(announced.value(QStringLiteral("org.gnome.desktop.interface cursor-size")).toInt(), 24);
    EXPECT_EQ(announced.value(QStringLiteral("org.gnome.desktop.interface gtk-theme")).toString(), QStringLiteral("Grassfield-red"));
    EXPECT_EQ(announced.value(QStringLiteral("org.gnome.desktop.wm.preferences button-layout")).toString(),
              QStringLiteral("close,minimize,maximize:"));
    EXPECT_EQ(announced.value(QStringLiteral("org.freedesktop.appearance color-scheme")).toUInt(), 2u);
}

// ADR-0020 §2: a read that hangs (a home that stops answering) is not waited for. The start waits startWaitMs at most and
// answers the defaults; the calls are answered at once all along; a late read is applied when it answers, and a change made
// while a read hangs is read once more after it.
TEST(SettingsBackend, AHungReadIsNotWaitedFor)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    const QString file = dir.path() + QStringLiteral("/grassfield.json");
    writeAtomically(file, R"({"appearance": "light", "accent": {"color": "pink"}})");
    // Reads number `hang` (1-based) block until the test releases them.
    auto release = std::make_shared<std::promise<void>>();
    std::shared_future<void> released = release->get_future().share();
    auto reads = std::make_shared<std::atomic<int>>(0);
    const auto reader = [reads](int hang, const std::shared_future<void> &released) {
        return [released, reads, hang](const QString &path) {
            if (reads->fetch_add(1) + 1 == hang)
                released.wait();
            return readSettingsFile(path);
        };
    };
    SettingsBackend::Options options;
    options.configFile = file;
    options.clock = [] { return kNoon; };
    options.startWaitMs = 100;
    options.readCutMs = 200;

    // The first read hangs: the start does not wait for it, the defaults are answered at once, then the file's values.
    options.reader = reader(1, released);
    QElapsedTimer started;
    started.start();
    {
        SettingsBackend backend(options);
        EXPECT_LT(started.elapsed(), 1000);
        EXPECT_EQ(backend.Read(QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("gtk-theme")).variant().toString(),
                  QStringLiteral("Grassfield-multicolor-dark"));
        release->set_value();
        EXPECT_TRUE(spin([&] {
            return backend.Read(QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("gtk-theme")).variant().toString()
                == QStringLiteral("Grassfield-pink");
        }));
    }

    // A later read hangs: the last settings stay, no second read starts beside it, and the change made meanwhile is read
    // once more when it answers.
    release = std::make_shared<std::promise<void>>();
    released = release->get_future().share();
    reads->store(0);
    options.reader = reader(2, released);
    SettingsBackend backend(options);
    const auto theme = [&] {
        return backend.Read(QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("gtk-theme")).variant().toString();
    };
    ASSERT_EQ(theme(), QStringLiteral("Grassfield-pink"));
    writeAtomically(file, R"({"appearance": "light", "accent": {"color": "orange"}})"); // read 2: hangs
    ASSERT_TRUE(spin([&] { return reads->load() == 2; }));
    writeAtomically(file, R"({"appearance": "light", "accent": {"color": "red"}})");
    spin([] { return false; }, 400); // past readCutMs
    EXPECT_EQ(reads->load(), 2);
    EXPECT_EQ(theme(), QStringLiteral("Grassfield-pink"));
    release->set_value();
    ASSERT_TRUE(spin([&] { return theme() == QStringLiteral("Grassfield-red"); })) << theme().toStdString();
    EXPECT_TRUE(spin([&] { return reads->load() == 3; })) << reads->load(); // the read once more, on its own thread
    spin([] { return false; }, 200);
    EXPECT_EQ(reads->load(), 3);
}

// The minute timer of "auto" reads the clock, never the file, and does not run for any other appearance.
TEST(SettingsBackend, TheMinuteTimerReadsNoFile)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    const QString file = dir.path() + QStringLiteral("/grassfield.json");
    for (const char *text : {R"({"appearance": "dark"})", R"({"appearance": "auto"})"}) {
        writeAtomically(file, text);
        auto reads = std::make_shared<std::atomic<int>>(0);
        SettingsBackend::Options options;
        options.configFile = file;
        options.clock = [] { return kNoon; };
        options.recheckMs = 20;
        options.reader = [reads](const QString &path) {
            reads->fetch_add(1);
            return readSettingsFile(path);
        };
        SettingsBackend backend(options);
        spin([] { return false; }, 300);
        EXPECT_EQ(reads->load(), 1) << text;
    }
}
