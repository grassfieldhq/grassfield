// The windows and tabs Files had (ADR-0086 B): files-windows.json in Grassfield's state directory, for the person only (0600).
//
//   {"version": 1, "opening": false,
//    "windows": [{"width": 920, "height": 560, "current": 0, "tabs": [{"url": "file:///home/u/Documents", "view": "list"}]}]}
//
// The file is not trusted: too large, not ours, or an address that is not absolute, and that part is left out. No password is written.
// "opening" is true from the moment its windows are opened until they are written again (WindowsMemory.qml, 2 s): found true, Files stopped
// while it opened them, and they are not opened again.
#pragma once

#include <QString>
#include <QVariantList>

class WindowsStore
{
public:
    static constexpr int kMaxWindows = 20;
    static constexpr int kMaxTabs = 50; // in a window
    static constexpr int kMaxAddressLength = 16384;
    static constexpr int kMaxFileSize = 2 * 1024 * 1024;

    explicit WindowsStore(const QString &file);

    // The windows kept, as Main.qml opens them: {width, height, current, tabs: [{url, view}]}. None when the last start could not open them.
    QVariantList windows() const;
    // The same, and the file says that they are being opened.
    QVariantList open();
    // Keeps `windows` in place of the ones before. False when the file could not be written.
    bool save(const QVariantList &windows);

    // What of `windows` is kept, bounded and without a password.
    static QVariantList clean(const QVariantList &windows);

private:
    bool write(const QVariantList &windows, bool opening) const;

    QString m_file;
};
