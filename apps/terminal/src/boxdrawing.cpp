#include "boxdrawing.h"

#include <QPainter>
#include <QPainterPath>
#include <cmath>

namespace terminal {

namespace {

// Which arms leave the middle of a cell, for U+2500..257F, read from the characters' Unicode names: up, right, down, left; 0 none,
// 1 light, 2 heavy, 3 double. Arcs and diagonals have none: they are drawn apart.
constexpr char kArms[] =
    "0101020210102020010102021010202001010202101020200110021001200220" // 2500
    "0011001200210022110012002100220010011002200120021110121021101120" // 2510
    "2120221012202220101110122011102120212012102220220111011202110212" // 2520
    "0121012202210222110111021201120221012102220122021111111212111212" // 2530
    "2111112121212112221111221221221212222122222122220101020210102020" // 2540
    "0303303003100130033000130031003313003100330010033001300313103130" // 2550
    "3330101330313033031301310333130331013303131331313333000000000000" // 2560
    "0000000000000000000110000100001000022000020000200201102001022010"; // 2570

struct Span {
    int from = 0, to = 0;
};

// The rectangles of one axis: where a line of each weight lies across it.
struct Axis {
    Axis(int size, int line)
    {
        light.from = (size - line) / 2;
        light.to = light.from + line;
        heavy.from = (size - 2 * line) / 2;
        heavy.to = heavy.from + 2 * line;
        rails = {light.from - line, light.to + line}; // a double line's two rails, the channel between them being `light`
    }
    const Span &of(int weight) const { return weight == 3 ? rails : weight == 2 ? heavy : light; }
    Span light, heavy, rails;
};

void lines(QPainter &p, int up, int right, int down, int left, int w, int h, int line)
{
    const Axis x(w, line), y(h, line);
    const auto fill = [&](int x0, int y0, int x1, int y1, QPainter::CompositionMode mode = QPainter::CompositionMode_Source) {
        p.setCompositionMode(mode);
        p.fillRect(QRect(x0, y0, x1 - x0, y1 - y0), Qt::white);
    };
    const auto clear = [&](int x0, int y0, int x1, int y1) { fill(x0, y0, x1, y1, QPainter::CompositionMode_Clear); };
    // An arm runs over the whole crossing: as far as the thickest line across it.
    const auto widest = [](int a, int b) { return a == 3 || b == 3 ? 3 : qMax(a, b); };
    const Span &acrossV = y.of(qMax(1, widest(left, right))), &acrossH = x.of(qMax(1, widest(up, down)));
    if (up)
        fill(x.of(up).from, 0, x.of(up).to, acrossV.to);
    if (down)
        fill(x.of(down).from, acrossV.from, x.of(down).to, h);
    if (left)
        fill(0, y.of(left).from, acrossH.to, y.of(left).to);
    if (right)
        fill(acrossH.from, y.of(right).from, w, y.of(right).to);
    // The channel of a double line: open to the middle when it crosses another double line or goes on straight past an arm; it
    // stops at a single line that ends or runs through it.
    const auto open = [](int opposite, int sideA, int sideB) { return sideA == 3 || sideB == 3 || (opposite == 3 && !(sideA && sideB)); };
    if (up == 3)
        clear(x.light.from, 0, x.light.to, open(down, left, right) ? y.light.to : y.light.from);
    if (down == 3)
        clear(x.light.from, open(up, left, right) ? y.light.from : y.light.to, x.light.to, h);
    if (left == 3)
        clear(0, y.light.from, open(right, up, down) ? x.light.to : x.light.from, y.light.to);
    if (right == 3)
        clear(open(left, up, down) ? x.light.from : x.light.to, y.light.from, w, y.light.to);
}

void dashes(QPainter &p, bool horizontal, int count, int thickness, int w, int h)
{
    const int length = horizontal ? w : h, across = horizontal ? h : w;
    const int at = (across - thickness) / 2;
    const int gap = qMax(1, length / (count * 4));
    for (int i = 0; i < count; ++i) {
        const int from = i * length / count + gap / 2, to = (i + 1) * length / count - (gap - gap / 2);
        const QRect r = horizontal ? QRect(from, at, qMax(1, to - from), thickness) : QRect(at, from, thickness, qMax(1, to - from));
        p.fillRect(r, Qt::white);
    }
}

void arc(QPainter &p, char32_t c, int w, int h, int line)
{
    const Axis ax(w, line), ay(h, line);
    const double x = ax.light.from + line / 2.0, y = ay.light.from + line / 2.0;
    const bool right = c == 0x256D || c == 0x2570, down = c == 0x256D || c == 0x256E;
    const double r = qMin(right ? w - x : x, down ? h - y : y);
    const double sx = right ? 1 : -1, sy = down ? 1 : -1, k = r * 0.4477; // a quarter of a circle as one Bézier curve
    QPainterPath path(QPointF(x, down ? h : 0));
    path.lineTo(x, y + sy * r);
    path.cubicTo(x, y + sy * k, x + sx * k, y, x + sx * r, y);
    path.lineTo(right ? w : 0, y);
    p.setRenderHint(QPainter::Antialiasing);
    p.strokePath(path, QPen(Qt::white, line, Qt::SolidLine, Qt::FlatCap));
}

void block(QPainter &p, char32_t c, int w, int h)
{
    const auto part = [](int size, int eighths) { return qRound(size * eighths / 8.0); };
    const auto fill = [&](int x0, int y0, int x1, int y1, int alpha = 255) { p.fillRect(QRect(x0, y0, x1 - x0, y1 - y0), QColor(255, 255, 255, alpha)); };
    if (c == 0x2580) {
        fill(0, 0, w, part(h, 4));
    } else if (c <= 0x2588) {
        fill(0, h - part(h, int(c - 0x2580)), w, h);
    } else if (c <= 0x258F) {
        fill(0, 0, part(w, int(0x2590 - c)), h);
    } else if (c == 0x2590) {
        fill(part(w, 4), 0, w, h);
    } else if (c <= 0x2593) {
        fill(0, 0, w, h, 64 * int(c - 0x2590));
    } else if (c == 0x2594) {
        fill(0, 0, w, part(h, 1));
    } else if (c == 0x2595) {
        fill(w - part(w, 1), 0, w, h);
    } else {
        // 1 upper left, 2 upper right, 4 lower left, 8 lower right
        static const int quadrants[] = {4, 8, 1, 13, 9, 7, 11, 2, 6, 14};
        const int q = quadrants[c - 0x2596], mx = part(w, 4), my = part(h, 4);
        if (q & 1)
            fill(0, 0, mx, my);
        if (q & 2)
            fill(mx, 0, w, my);
        if (q & 4)
            fill(0, my, mx, h);
        if (q & 8)
            fill(mx, my, w, h);
    }
}

void sextant(QPainter &p, char32_t c, int w, int h)
{
    // The block counts the patterns of six squares and leaves out those that have a character already: none, all, a half.
    int bits = int(c - 0x1FB00) + 1;
    bits += bits >= 0x15;
    bits += bits >= 0x2A;
    const int mx = qRound(w / 2.0), y[4] = {0, qRound(h / 3.0), qRound(h * 2 / 3.0), h};
    for (int i = 0; i < 6; ++i) {
        if (bits & (1 << i))
            p.fillRect(QRect(i & 1 ? mx : 0, y[i / 2], i & 1 ? w - mx : mx, y[i / 2 + 1] - y[i / 2]), Qt::white);
    }
}

void eighths(QPainter &p, char32_t c, int w, int h)
{
    const auto px = [&](int e) { return qRound(w * e / 8.0); };
    const auto py = [&](int e) { return qRound(h * e / 8.0); };
    const auto fill = [&](int x0, int y0, int x1, int y1) { p.fillRect(QRect(px(x0), py(y0), px(x1) - px(x0), py(y1) - py(y0)), Qt::white); };
    const int n = int(c - 0x1FB70);
    if (n <= 5) { // one upright eighth, the second to the seventh
        fill(n + 1, 0, n + 2, 8);
    } else if (n <= 0x0B) { // one level eighth
        fill(0, n - 5, 8, n - 4);
    } else if (n <= 0x0F) { // an upright eighth at a side and a level one
        const bool leftSide = n <= 0x0D, lower = n == 0x0C || n == 0x0F;
        fill(leftSide ? 0 : 7, 0, leftSide ? 1 : 8, 8);
        fill(0, lower ? 7 : 0, 8, lower ? 8 : 1);
    } else if (n == 0x10) {
        fill(0, 0, 8, 1);
        fill(0, 7, 8, 8);
    } else if (n == 0x11) { // the first, third, fifth and eighth
        for (const int e : {0, 2, 4, 7})
            fill(0, e, 8, e + 1);
    } else { // upper parts, then right parts, of 2, 3, 5, 6 and 7 eighths
        static const int parts[] = {2, 3, 5, 6, 7};
        if (n <= 0x16)
            fill(0, 0, 8, parts[n - 0x12]);
        else
            fill(8 - parts[n - 0x17], 0, 8, 8);
    }
}

void braille(QPainter &p, char32_t c, int w, int h)
{
    static const int column[8] = {0, 0, 0, 1, 1, 1, 0, 1}, row[8] = {0, 1, 2, 0, 1, 2, 3, 3};
    const double r = qMax(0.75, qMin(w / 4.0, h / 8.0) * 0.62);
    p.setRenderHint(QPainter::Antialiasing);
    p.setPen(Qt::NoPen);
    p.setBrush(Qt::white);
    for (int i = 0; i < 8; ++i) {
        if ((c - 0x2800) & (1u << i))
            p.drawEllipse(QPointF(w * (0.25 + 0.5 * column[i]), h * (0.125 + 0.25 * row[i])), r, r);
    }
}

// The shapes that join the coloured parts of a prompt, in the private use area where the fonts for prompts put them.
void promptShape(QPainter &p, char32_t c, int w, int h, int line)
{
    const int n = int(c - 0xE0B0);
    p.setRenderHint(QPainter::Antialiasing);
    QPainterPath path;
    const bool outline = n & 1;
    if (n < 4) { // wedges: right, right outline, left, left outline
        const double from = n < 2 ? 0 : w, to = n < 2 ? w : 0;
        path.moveTo(from, 0);
        path.lineTo(to, h / 2.0);
        path.lineTo(from, h);
    } else if (n < 8) { // half rounds
        const bool right = n < 6;
        path.moveTo(right ? 0 : w, 0);
        path.arcTo(right ? QRectF(-w, 0, 2 * w, h) : QRectF(0, 0, 2 * w, h), 90, right ? -180 : 180);
    } else { // corners cut by a diagonal: lower left, lower right, upper left, upper right, each filled then as its line
        const int corner = (n - 8) / 2;
        const bool falling = corner == 0 || corner == 3; // from the upper left to the lower right
        path.moveTo(falling ? 0 : w, 0);
        path.lineTo(falling ? w : 0, h);
        if (!outline)
            path.lineTo(corner == 0 || corner == 2 ? 0 : w, corner < 2 ? h : 0);
    }
    if (outline) {
        p.strokePath(path, QPen(Qt::white, line));
    } else {
        path.closeSubpath();
        p.fillPath(path, Qt::white);
    }
}

} // namespace

bool isDrawn(char32_t c)
{
    return (c >= 0x2500 && c <= 0x259F) || (c >= 0x2800 && c <= 0x28FF) || (c >= 0xE0B0 && c <= 0xE0BF) || (c >= 0x1FB00 && c <= 0x1FB3B)
        || (c >= 0x1FB70 && c <= 0x1FB8B);
}

QImage drawnCharacter(char32_t c, int w, int h, int line)
{
    QImage image(qMax(1, w), qMax(1, h), QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    line = qBound(1, line, qMax(1, qMin(w, h) / 4));
    QPainter p(&image);
    if (c >= 0x2500 && c <= 0x257F) {
        const bool heavy = c & 1;
        if (c >= 0x256D && c <= 0x2570) {
            arc(p, c, w, h, line);
        } else if (c >= 0x2571 && c <= 0x2573) {
            p.setRenderHint(QPainter::Antialiasing);
            p.setPen(QPen(Qt::white, line, Qt::SolidLine, Qt::SquareCap)); // past the corner, where the next cell takes over
            if (c != 0x2572)
                p.drawLine(QPointF(0, h), QPointF(w, 0));
            if (c != 0x2571)
                p.drawLine(QPointF(0, 0), QPointF(w, h));
        } else if ((c >= 0x2504 && c <= 0x250B) || (c >= 0x254C && c <= 0x254F)) {
            dashes(p, (c & 2) == 0, c >= 0x254C ? 2 : c >= 0x2508 ? 4 : 3, heavy ? 2 * line : line, w, h);
        } else {
            const char *a = kArms + (c - 0x2500) * 4;
            lines(p, a[0] - '0', a[1] - '0', a[2] - '0', a[3] - '0', w, h, line);
        }
    } else if (c >= 0x2580 && c <= 0x259F) {
        block(p, c, w, h);
    } else if (c >= 0x2800 && c <= 0x28FF) {
        braille(p, c, w, h);
    } else if (c >= 0xE0B0 && c <= 0xE0BF) {
        promptShape(p, c, w, h, line);
    } else if (c >= 0x1FB00 && c <= 0x1FB3B) {
        sextant(p, c, w, h);
    } else if (c >= 0x1FB70 && c <= 0x1FB8B) {
        eighths(p, c, w, h);
    }
    return image;
}

QImage drawnUnderline(Underline style, int w, int line)
{
    const int height = style == Underline::Curly ? 3 * line + 1 : line;
    QImage image(qMax(1, w), qMax(1, height), QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    QPainter p(&image);
    if (style == Underline::Curly) {
        // One whole wave a cell, from the middle to the middle, so it goes on in the next one.
        const double middle = height / 2.0, amplitude = line;
        QPainterPath path(QPointF(-1, middle + amplitude * std::sin(-2 * M_PI / w)));
        for (int i = 0; i <= 4 * w + 4; ++i)
            path.lineTo(i / 4.0, middle + amplitude * std::sin(2 * M_PI * i / (4.0 * w)));
        p.setRenderHint(QPainter::Antialiasing);
        p.strokePath(path, QPen(Qt::white, line, Qt::SolidLine, Qt::FlatCap));
    } else {
        const int count = style == Underline::Dotted ? qMax(1, w / (2 * line)) : 1;
        for (int i = 0; i < count; ++i) {
            const int from = i * w / count, to = (i + 1) * w / count, inked = style == Underline::Dotted ? line : qMax(1, w * 5 / 8);
            p.fillRect(QRect(from + (to - from - inked) / 2, 0, inked, height), Qt::white);
        }
    }
    return image;
}

} // namespace terminal
