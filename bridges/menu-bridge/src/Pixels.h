#pragma once

// Pictures made of the raw pixels applications send over D-Bus (ADR-0008 amendment 2026-12-25; docs/specs/security-images.md):
// a notification's image-data and a status item's IconPixmap. The shell only decodes images Grassfield made, so it never loads these
// pixels as they came: the bridge takes them, checks that the size, the format and the length of the data agree, makes them small and
// writes a PNG of its own, and the shell shows that file.
//
// Pure logic (QtCore only), unit-tested in tests/unit/menu-bridge/tst_pictures.cpp.

#include <QByteArray>
#include <QByteArrayView>

#include <cstdint>
#include <optional>

namespace gf::menubridge::pictures {

    inline constexpr int kMaxSide    = 4096; // px of a side an application may send
    inline constexpr int kNotifySide = 256;  // px of a side of a notification's picture: the largest the shell shows
    inline constexpr int kTraySide   = 64;   // px of a side of a status item's picture

    // Checked pixels: width x height, 4 bytes each (red, green, blue, alpha; not premultiplied), rows without padding.
    struct Pixels {
        int        width  = 0;
        int        height = 0;
        QByteArray rgba;
    };

    // The pixels of a notification's image-data (iiibiiay), at most `side` px a side; nullopt when the header or the length of the
    // data does not hold: a size out of 1..kMaxSide, other than 8 bits, channels that are not 3, or 4 with alpha, a row shorter than
    // its pixels, fewer bytes than the rows need.
    std::optional<Pixels> fromNotification(int width, int height, int rowstride, bool alpha, int bits, int channels, QByteArrayView data, int side = kNotifySide);
    // The pixels of one IconPixmap (iiay: ARGB, most significant byte first), at most `side` px a side; nullopt as above.
    std::optional<Pixels> fromTray(int width, int height, QByteArrayView data, int side = kTraySide);

    // `top` drawn over `base`, stretched over all of it (a status item's overlay).
    Pixels over(const Pixels& base, const Pixels& top);

    // The PNG file of `pixels`; empty for none.
    QByteArray png(const Pixels& pixels);

} // namespace gf::menubridge::pictures
