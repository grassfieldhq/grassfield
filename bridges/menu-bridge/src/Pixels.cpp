#include "Pixels.h"

#include <QtEndian>

#include <algorithm>
#include <array>

namespace gf::menubridge::pictures {

    namespace {
        // One source pixel as red, green, blue, alpha.
        using Rgba = std::array<uint8_t, 4>;

        // The picture `read(x, y)` of width x height as at most `side` px a side: each pixel the mean of the ones it stands for, the
        // colours weighted by their alpha (a transparent pixel's colour does not show at an edge).
        template <typename Read>
        Pixels fit(int width, int height, int side, const Read& read) {
            Pixels    out;
            const int longest = std::max(width, height);
            out.width         = longest <= side ? width : std::max(1, static_cast<int>(static_cast<qint64>(width) * side / longest));
            out.height        = longest <= side ? height : std::max(1, static_cast<int>(static_cast<qint64>(height) * side / longest));
            out.rgba.resize(static_cast<qsizetype>(out.width) * out.height * 4);
            auto* to = reinterpret_cast<uint8_t*>(out.rgba.data());
            for (int y = 0; y < out.height; ++y) {
                const int y0 = static_cast<int>(static_cast<qint64>(y) * height / out.height);
                const int y1 = std::max(y0 + 1, static_cast<int>(static_cast<qint64>(y + 1) * height / out.height));
                for (int x = 0; x < out.width; ++x) {
                    const int x0 = static_cast<int>(static_cast<qint64>(x) * width / out.width);
                    const int x1 = std::max(x0 + 1, static_cast<int>(static_cast<qint64>(x + 1) * width / out.width));
                    uint64_t  sum[3] = {0, 0, 0}, alpha = 0;
                    for (int sy = y0; sy < y1; ++sy) {
                        for (int sx = x0; sx < x1; ++sx) {
                            const Rgba p = read(sx, sy);
                            for (int c = 0; c < 3; ++c)
                                sum[c] += static_cast<uint64_t>(p[c]) * p[3];
                            alpha += p[3];
                        }
                    }
                    const uint64_t count = static_cast<uint64_t>(x1 - x0) * static_cast<uint64_t>(y1 - y0);
                    for (int c = 0; c < 3; ++c)
                        *to++ = alpha == 0 ? 0 : static_cast<uint8_t>((sum[c] + alpha / 2) / alpha);
                    *to++ = static_cast<uint8_t>((alpha + count / 2) / count);
                }
            }
            return out;
        }

        bool sized(int width, int height) {
            return width >= 1 && height >= 1 && width <= kMaxSide && height <= kMaxSide;
        }

        uint32_t crc(QByteArrayView data) {
            static const std::array<uint32_t, 256> table = [] {
                std::array<uint32_t, 256> t{};
                for (uint32_t n = 0; n < 256; ++n) {
                    uint32_t c = n;
                    for (int k = 0; k < 8; ++k)
                        c = (c & 1U) != 0 ? 0xEDB88320U ^ (c >> 1) : c >> 1;
                    t[n] = c;
                }
                return t;
            }();
            uint32_t c = 0xFFFFFFFFU;
            for (const char b : data)
                c = table[(c ^ static_cast<uint8_t>(b)) & 0xFFU] ^ (c >> 8);
            return c ^ 0xFFFFFFFFU;
        }

        QByteArray be32(uint32_t v) {
            QByteArray b(4, Qt::Uninitialized);
            qToBigEndian(v, b.data());
            return b;
        }

        // A PNG chunk: length, type and data, checksum of the two.
        QByteArray chunk(const char* type, const QByteArray& data) {
            const QByteArray body = QByteArray(type, 4) + data;
            return be32(static_cast<uint32_t>(data.size())) + body + be32(crc(body));
        }
    } // namespace

    std::optional<Pixels> fromNotification(int width, int height, int rowstride, bool alpha, int bits, int channels, QByteArrayView data, int side) {
        if (!sized(width, height) || bits != 8 || channels != (alpha ? 4 : 3))
            return std::nullopt;
        const qint64 row = static_cast<qint64>(width) * channels;
        // The last row may come without its padding.
        if (rowstride < row || data.size() < static_cast<qint64>(rowstride) * (height - 1) + row)
            return std::nullopt;
        const auto* from = reinterpret_cast<const uint8_t*>(data.data());
        return fit(width, height, side, [=](int x, int y) -> Rgba {
            const uint8_t* p = from + static_cast<qsizetype>(y) * rowstride + static_cast<qsizetype>(x) * channels;
            return {p[0], p[1], p[2], alpha ? p[3] : uint8_t{255}};
        });
    }

    std::optional<Pixels> fromTray(int width, int height, QByteArrayView data, int side) {
        if (!sized(width, height) || data.size() < static_cast<qint64>(width) * height * 4)
            return std::nullopt;
        const auto* from = reinterpret_cast<const uint8_t*>(data.data());
        return fit(width, height, side, [=](int x, int y) -> Rgba {
            const uint8_t* p = from + (static_cast<qsizetype>(y) * width + x) * 4;
            return {p[1], p[2], p[3], p[0]};
        });
    }

    Pixels over(const Pixels& base, const Pixels& top) {
        Pixels out = base;
        if (top.rgba.isEmpty() || base.rgba.isEmpty())
            return out;
        auto*       to   = reinterpret_cast<uint8_t*>(out.rgba.data());
        const auto* from = reinterpret_cast<const uint8_t*>(top.rgba.constData());
        for (int y = 0; y < out.height; ++y) {
            for (int x = 0; x < out.width; ++x) {
                const uint8_t* t = from + (static_cast<qsizetype>(y * top.height / out.height) * top.width + x * top.width / out.width) * 4;
                uint8_t*       b = to + (static_cast<qsizetype>(y) * out.width + x) * 4;
                const int      ta = t[3], rest = b[3] * (255 - ta), a = ta * 255 + rest; // alpha x 255
                for (int c = 0; c < 3; ++c)
                    b[c] = a == 0 ? 0 : static_cast<uint8_t>((t[c] * ta * 255 + b[c] * rest + a / 2) / a);
                b[3] = static_cast<uint8_t>((a + 127) / 255);
            }
        }
        return out;
    }

    QByteArray png(const Pixels& pixels) {
        if (pixels.width < 1 || pixels.height < 1 || pixels.rgba.size() != static_cast<qsizetype>(pixels.width) * pixels.height * 4)
            return {};
        const qsizetype row = static_cast<qsizetype>(pixels.width) * 4;
        QByteArray      raw;
        raw.reserve((row + 1) * pixels.height);
        for (int y = 0; y < pixels.height; ++y) {
            raw += '\0'; // no filter
            raw += QByteArrayView(pixels.rgba).sliced(y * row, row);
        }
        QByteArray header = be32(static_cast<uint32_t>(pixels.width)) + be32(static_cast<uint32_t>(pixels.height));
        header += QByteArray("\x08\x06\x00\x00\x00", 5); // 8 bits, red green blue alpha, not interlaced
        // qCompress puts the length before the zlib stream.
        return QByteArray("\x89PNG\r\n\x1a\n", 8) + chunk("IHDR", header) + chunk("IDAT", qCompress(raw, 6).sliced(4)) + chunk("IEND", {});
    }

} // namespace gf::menubridge::pictures
