#include "pasteas.h"

#include <QVarLengthArray>

#include <algorithm>

namespace ClipLogic
{
namespace
{
bool isHtmlSpace(QChar c)
{
    return c == QLatin1Char(' ') || c == QLatin1Char('\t') || c == QLatin1Char('\n') || c == QLatin1Char('\r') || c == QLatin1Char('\f');
}

bool isDigit(QChar c)
{
    return c >= QLatin1Char('0') && c <= QLatin1Char('9');
}

bool isAsciiLetter(QChar c)
{
    return (c >= QLatin1Char('a') && c <= QLatin1Char('z')) || (c >= QLatin1Char('A') && c <= QLatin1Char('Z'));
}

bool isLineBreak(QChar c)
{
    const char16_t u = c.unicode();
    return u == '\n' || u == '\r' || u == '\v' || u == '\f' || u == 0x85 || u == 0x2028 || u == 0x2029;
}

qsizetype longestRun(const QString &text, QChar of)
{
    qsizetype longest = 0;
    qsizetype run = 0;
    for (const QChar c : text) {
        run = c == of ? run + 1 : 0;
        longest = std::max(longest, run);
    }
    return longest;
}

// --- JSON -------------------------------------------------------------------------------------------------------------------

// The end of the string that starts at `i` (after its closing quote), -1 when it is not one.
qsizetype jsonStringEnd(const QString &s, qsizetype i)
{
    for (++i; i < s.size(); ++i) {
        const char16_t c = s.at(i).unicode();
        if (c == '"')
            return i + 1;
        if (c < 0x20)
            return -1;
        if (c != '\\')
            continue;
        if (++i >= s.size())
            return -1;
        const char16_t e = s.at(i).unicode();
        if (e == 'u') {
            for (int k = 0; k < 4; ++k) {
                if (++i >= s.size())
                    return -1;
                const QChar h = s.at(i).toLower();
                if (!isDigit(h) && !(h >= QLatin1Char('a') && h <= QLatin1Char('f')))
                    return -1;
            }
        } else if (!QLatin1String("\"\\/bfnrt").contains(QChar(e))) {
            return -1;
        }
    }
    return -1;
}

qsizetype jsonNumberEnd(const QString &s, qsizetype i)
{
    const auto digits = [&s, &i] {
        const qsizetype from = i;
        while (i < s.size() && isDigit(s.at(i)))
            ++i;
        return i > from;
    };
    if (i < s.size() && s.at(i) == QLatin1Char('-'))
        ++i;
    if (i < s.size() && s.at(i) == QLatin1Char('0'))
        ++i;
    else if (!digits())
        return -1;
    if (i < s.size() && s.at(i) == QLatin1Char('.')) {
        ++i;
        if (!digits())
            return -1;
    }
    if (i < s.size() && (s.at(i) == QLatin1Char('e') || s.at(i) == QLatin1Char('E'))) {
        ++i;
        if (i < s.size() && (s.at(i) == QLatin1Char('+') || s.at(i) == QLatin1Char('-')))
            ++i;
        if (!digits())
            return -1;
    }
    return i;
}

// The end of a string, a number or a literal at `i`, -1 when there is none.
qsizetype jsonScalarEnd(const QString &s, qsizetype i)
{
    if (s.at(i) == QLatin1Char('"'))
        return jsonStringEnd(s, i);
    for (const char *word : {"true", "false", "null"}) {
        const QLatin1String w(word);
        if (QStringView(s).sliced(i).startsWith(w))
            return i + w.size();
    }
    return jsonNumberEnd(s, i);
}

// --- HTML to Markdown -------------------------------------------------------------------------------------------------------

struct Tag {
    QString name; // lower case
    bool closing = false;
    QString href, src, alt, style, start;
};

// The text with its entities replaced by what they stand for.
QString decoded(QStringView text)
{
    QString out;
    out.reserve(text.size());
    for (qsizetype i = 0; i < text.size(); ++i) {
        const QChar c = text.at(i);
        if (c == QLatin1Char('&')) {
            const qsizetype length = text.sliced(i + 1).left(10).indexOf(QLatin1Char(';'));
            bool known = false;
            const QString value = length > 0 ? htmlEntity(text.sliced(i + 1, length).toString(), &known) : QString();
            if (known) {
                out += value;
                i += length + 1;
                continue;
            }
        }
        out += c;
    }
    return out;
}

// Reads the tag that starts at `i` ('<' followed by a letter, or by '/' and a letter) and moves past it; false when it never ends.
bool readTag(const QString &s, qsizetype &i, Tag *tag)
{
    const qsizetype n = s.size();
    ++i;
    if (s.at(i) == QLatin1Char('/')) {
        tag->closing = true;
        ++i;
    }
    qsizetype from = i;
    while (i < n && (s.at(i).isLetterOrNumber()))
        ++i;
    tag->name = s.sliced(from, i - from).toLower();
    while (i < n) {
        while (i < n && (isHtmlSpace(s.at(i)) || s.at(i) == QLatin1Char('/')))
            ++i;
        if (i >= n)
            return false;
        if (s.at(i) == QLatin1Char('>')) {
            ++i;
            return true;
        }
        from = i;
        ++i; // an attribute name may start with '='
        while (i < n && !isHtmlSpace(s.at(i)) && s.at(i) != QLatin1Char('/') && s.at(i) != QLatin1Char('>') && s.at(i) != QLatin1Char('='))
            ++i;
        const QStringView name = QStringView(s).sliced(from, i - from);
        while (i < n && isHtmlSpace(s.at(i)))
            ++i;
        if (i >= n || s.at(i) != QLatin1Char('='))
            continue;
        ++i;
        while (i < n && isHtmlSpace(s.at(i)))
            ++i;
        if (i >= n)
            return false;
        QStringView value;
        if (s.at(i) == QLatin1Char('"') || s.at(i) == QLatin1Char('\'')) {
            const QChar quote = s.at(i++);
            const qsizetype end = s.indexOf(quote, i);
            if (end < 0)
                return false;
            value = QStringView(s).sliced(i, end - i);
            i = end + 1;
        } else {
            from = i;
            while (i < n && !isHtmlSpace(s.at(i)) && s.at(i) != QLatin1Char('>'))
                ++i;
            value = QStringView(s).sliced(from, i - from);
        }
        for (const auto &[wanted, field] : {std::pair("href", &tag->href), std::pair("src", &tag->src), std::pair("alt", &tag->alt),
                                            std::pair("style", &tag->style), std::pair("start", &tag->start)}) {
            if (field->isNull() && name.compare(QLatin1String(wanted), Qt::CaseInsensitive) == 0)
                *field = decoded(value);
        }
    }
    return false;
}

// A link or picture target kept in the Markdown: web and mail addresses only (a relative one means nothing away from its page, a
// data: one is the picture itself), written so that it cannot end the target early. "" when it is not kept.
QString target(const QString &address)
{
    QString out;
    const QString trimmed = address.trimmed();
    if (!trimmed.startsWith(QLatin1String("https://"), Qt::CaseInsensitive) && !trimmed.startsWith(QLatin1String("http://"), Qt::CaseInsensitive)
        && !trimmed.startsWith(QLatin1String("mailto:"), Qt::CaseInsensitive))
        return out;
    out.reserve(trimmed.size());
    for (const QChar c : trimmed) {
        const char16_t u = c.unicode();
        if (u == ' ' || u == '(' || u == ')' || u == '<' || u == '>' || u == '\\')
            out += QLatin1Char('%') + QString::number(u, 16).toUpper();
        else if (u >= 0x20 && u != 0x7f)
            out += c;
    }
    return out;
}

// Writes CommonMark (with GitHub's tables and strikethrough) from the tags and texts of the HTML, in order. Emphasis, links and
// spaces are written only when a text follows, so "<b> word </b>" gives " **word** " and an empty element nothing.
class MarkdownWriter
{
public:
    // False once kFormCap is passed.
    bool withinCap() const { return m_out.size() + m_cell.size() + m_cellChars + m_raw.size() <= kFormCap; }

    void open(const Tag &tag)
    {
        const QString &name = tag.name;
        if (m_pre > 0) {
            if (name == QLatin1String("pre"))
                ++m_pre;
            else if (name == QLatin1String("br"))
                m_raw += QLatin1Char('\n');
            return;
        }
        if (const int level = headingLevel(name)) {
            breakBlock(2);
            m_heading = level;
        } else if (name == QLatin1String("br")) {
            lineBreak();
        } else if (name == QLatin1String("b") || name == QLatin1String("strong")) {
            // Google Docs wraps the whole copy in <b style="font-weight:normal">.
            static const QStringList light = {QStringLiteral("font-weight:normal"), QStringLiteral("font-weight:400")};
            const QString style = QString(tag.style).remove(QLatin1Char(' ')).toLower();
            const bool plain = std::any_of(light.begin(), light.end(), [&style](const QString &s) { return style.contains(s); });
            openMark(Mark::Bold, !plain);
        } else if (name == QLatin1String("i") || name == QLatin1String("em")) {
            openMark(Mark::Italic, true);
        } else if (name == QLatin1String("s") || name == QLatin1String("del") || name == QLatin1String("strike")) {
            openMark(Mark::Struck, true);
        } else if (name == QLatin1String("a")) {
            endLink();
            if (const QString to = target(tag.href); !to.isEmpty())
                m_wanted.append({Mark::Link, ++m_links, to});
        } else if (isCode(name)) {
            ++m_code;
        } else if (name == QLatin1String("pre")) {
            if (m_inCell)
                return;
            if (m_code > 0)
                inlineCode();
            breakBlock(2);
            m_pre = 1;
        } else if (name == QLatin1String("img")) {
            picture(tag);
        } else if (name == QLatin1String("hr")) {
            if (m_inCell)
                return;
            breakBlock(2);
            newLine();
            m_out += QLatin1String("---");
            breakBlock(2);
        } else if (name == QLatin1String("ul") || name == QLatin1String("ol")) {
            bool ok = false;
            const int start = tag.start.toInt(&ok);
            breakBlock(m_lists.isEmpty() ? 2 : 1);
            m_lists.append({name == QLatin1String("ol"), ok && start >= 0 && start < 100000 ? start : 1, -1, false, true});
        } else if (name == QLatin1String("li")) {
            openItem();
        } else if (name == QLatin1String("blockquote")) {
            breakBlock(2);
            if (!m_inCell && m_containers.size() < kMarkdownDepth) {
                m_containers.append({true, {}, false});
                m_fresh = true;
            }
        } else if (name == QLatin1String("table")) {
            if (++m_tables == 1)
                breakBlock(2);
        } else if (name == QLatin1String("tr")) {
            if (m_tables == 1)
                closeRow();
        } else if (name == QLatin1String("td") || name == QLatin1String("th")) {
            if (m_tables == 1) {
                closeCell();
                m_inCell = true;
            } else {
                m_space = true;
            }
        } else if (isBlock(name)) {
            breakBlock(2);
        }
    }

    void close(const QString &name)
    {
        if (m_pre > 0) {
            if (name == QLatin1String("pre") && --m_pre == 0)
                fencedBlock();
            return;
        }
        if (headingLevel(name)) {
            breakBlock(2);
            m_heading = 0;
        } else if (name == QLatin1String("b") || name == QLatin1String("strong")) {
            closeMark(Mark::Bold);
        } else if (name == QLatin1String("i") || name == QLatin1String("em")) {
            closeMark(Mark::Italic);
        } else if (name == QLatin1String("s") || name == QLatin1String("del") || name == QLatin1String("strike")) {
            closeMark(Mark::Struck);
        } else if (name == QLatin1String("a")) {
            endLink();
        } else if (isCode(name)) {
            if (m_code > 0 && --m_code == 0)
                inlineCode();
        } else if (name == QLatin1String("ul") || name == QLatin1String("ol")) {
            if (m_lists.isEmpty())
                return;
            closeItem();
            m_lists.removeLast();
            breakBlock(2);
        } else if (name == QLatin1String("li")) {
            closeItem();
            if (!m_lists.isEmpty() && m_lists.last().implied)
                m_lists.removeLast();
        } else if (name == QLatin1String("blockquote")) {
            breakBlock(2);
            if (m_inCell) // one inside a cell began nothing
                return;
            for (qsizetype i = m_containers.size() - 1; i >= 0; --i) {
                if (!m_containers.at(i).quote)
                    continue;
                // The lists left open inside the quote end with it.
                while (!m_lists.isEmpty() && m_lists.last().container > i)
                    m_lists.removeLast();
                m_containers.resize(i);
                break;
            }
            m_fresh = false;
            breakBlock(2);
        } else if (name == QLatin1String("td") || name == QLatin1String("th")) {
            if (m_tables == 1)
                closeCell();
        } else if (name == QLatin1String("tr")) {
            if (m_tables == 1)
                closeRow();
        } else if (name == QLatin1String("table")) {
            if (m_tables == 1)
                table();
            m_tables = std::max(0, m_tables - 1);
        } else if (isBlock(name)) {
            breakBlock(2);
        }
    }

    void text(const QString &raw)
    {
        if (m_pre > 0) {
            m_raw += raw;
            return;
        }
        // Spaces collapse to one, which is written only when a text follows on the same line.
        for (qsizetype i = 0; i < raw.size();) {
            if (isHtmlSpace(raw.at(i))) {
                m_space = true;
                ++i;
                continue;
            }
            const qsizetype from = i;
            while (i < raw.size() && !isHtmlSpace(raw.at(i)))
                ++i;
            const QStringView word = QStringView(raw).sliced(from, i - from);
            if (m_code > 0) {
                if (m_space && !m_raw.isEmpty())
                    m_raw += QLatin1Char(' ');
                else if (m_space)
                    m_spaceBeforeCode = true;
                m_space = false;
                m_raw += word;
            } else {
                escaped(word, startText());
            }
        }
    }

    QString finish()
    {
        if (m_pre > 0)
            fencedBlock();
        if (m_code > 0)
            inlineCode();
        if (m_tables > 0)
            table();
        closeMarksTo(0);
        return m_out.trimmed();
    }

private:
    enum class Mark { Bold, Italic, Struck, Link };
    struct Marked {
        Mark mark = Mark::Bold;
        int serial = 0; // links: two in a row stay two
        QString to;
        bool operator==(const Marked &o) const { return mark == o.mark && serial == o.serial; }
    };
    struct Container {
        bool quote = false;
        QString marker; // a list item: "- " or "3. "
        bool begun = false; // a line of it was written
    };
    struct List {
        bool ordered = false;
        int next = 1;
        qsizetype container = -1; // its open item's place in m_containers, -1 when none is open
        bool implied = false; // an item without a list
        bool first = true;
    };

    static int headingLevel(const QString &name)
    {
        return name.size() == 2 && name.at(0) == QLatin1Char('h') && name.at(1) >= QLatin1Char('1') && name.at(1) <= QLatin1Char('6')
            ? name.at(1).unicode() - '0'
            : 0;
    }
    static bool isCode(const QString &name)
    {
        return name == QLatin1String("code") || name == QLatin1String("kbd") || name == QLatin1String("samp") || name == QLatin1String("tt");
    }
    static bool isBlock(const QString &name)
    {
        static const QStringList blocks = {
            QStringLiteral("p"), QStringLiteral("div"), QStringLiteral("section"), QStringLiteral("article"), QStringLiteral("header"),
            QStringLiteral("footer"), QStringLiteral("main"), QStringLiteral("nav"), QStringLiteral("aside"), QStringLiteral("address"),
            QStringLiteral("figure"), QStringLiteral("figcaption"), QStringLiteral("dl"), QStringLiteral("dt"), QStringLiteral("dd"),
            QStringLiteral("details"), QStringLiteral("summary"), QStringLiteral("center"), QStringLiteral("caption")};
        return blocks.contains(name);
    }

    QString &sink() { return m_inCell ? m_cell : m_out; }

    // What follows starts a new line (1) or a new paragraph (2); in a table's cell, a space. Right after a quote's or an item's
    // start the line is already new.
    void breakBlock(int lines)
    {
        m_breaks = 0;
        if (m_inCell || m_code > 0) {
            m_space = true;
            return;
        }
        closeMarksTo(0);
        m_space = false;
        if (!m_fresh)
            m_need = std::max(m_need, lines);
    }

    void lineBreak()
    {
        if (m_inCell || m_heading > 0 || m_code > 0)
            m_space = true;
        else
            ++m_breaks;
    }

    // An element inside another of its kind adds no mark; its end is matched all the same (m_elements says which one added it).
    void openMark(Mark mark, bool marks)
    {
        const bool adds = marks && std::none_of(m_wanted.cbegin(), m_wanted.cend(), [mark](const Marked &m) { return m.mark == mark; });
        if (adds)
            m_wanted.append({mark, 0, {}});
        m_elements[int(mark)].append(adds);
    }
    void closeMark(Mark mark)
    {
        QList<bool> &elements = m_elements[int(mark)];
        if (!elements.isEmpty() && elements.takeLast())
            unwant(mark);
    }
    void endLink() { unwant(Mark::Link); }
    void unwant(Mark mark)
    {
        m_wanted.removeIf([mark](const Marked &m) { return m.mark == mark; });
    }

    // Marks end when the next text comes (or its block ends), so a space between two of them is written outside both.
    qsizetype stillWanted() const
    {
        qsizetype same = 0;
        while (same < m_wanted.size() && same < m_written.size() && m_wanted.at(same) == m_written.at(same))
            ++same;
        return same;
    }
    void closeMarksTo(qsizetype keep)
    {
        while (m_written.size() > keep) {
            const Marked m = m_written.takeLast();
            sink() += m.mark == Mark::Link ? QLatin1String("](") + m.to + QLatin1Char(')') : sign(m.mark);
        }
    }
    void openMarks()
    {
        for (qsizetype i = m_written.size(); i < m_wanted.size(); ++i) {
            sink() += m_wanted.at(i).mark == Mark::Link ? QStringLiteral("[") : sign(m_wanted.at(i).mark);
            m_written.append(m_wanted.at(i));
        }
    }
    static QString sign(Mark mark)
    {
        return mark == Mark::Bold ? QStringLiteral("**") : mark == Mark::Italic ? QStringLiteral("*") : QStringLiteral("~~");
    }

    // A text or a picture comes: the line it goes on, the space before it and its marks. True at the start of a line.
    bool startText()
    {
        bool lineStart = false;
        closeMarksTo(m_breaks >= 2 ? 0 : stillWanted());
        if (m_inCell) {
            if (m_cell.isEmpty())
                m_space = false;
        } else {
            if (m_breaks >= 2)
                m_need = 2;
            if (m_need > 0 || m_out.isEmpty() || m_fresh) {
                newLine();
                lineStart = true;
            } else if (m_breaks == 1) {
                m_out += QLatin1String("  \n");
                writePrefix();
                m_space = false;
                lineStart = true;
            }
            m_breaks = 0;
        }
        if (m_space)
            sink() += QLatin1Char(' ');
        m_space = false;
        openMarks();
        return lineStart;
    }

    void newLine()
    {
        if (!m_out.isEmpty()) {
            m_out += QLatin1Char('\n');
            if (m_need >= 2) {
                QString blank;
                for (const Container &c : std::as_const(m_containers)) {
                    if (!c.begun)
                        break;
                    blank += c.quote ? QStringLiteral("> ") : QString(c.marker.size(), QLatin1Char(' '));
                }
                while (blank.endsWith(QLatin1Char(' ')))
                    blank.chop(1);
                m_out += blank + QLatin1Char('\n');
            }
        }
        writePrefix();
        if (m_heading > 0)
            m_out += QString(m_heading, QLatin1Char('#')) + QLatin1Char(' ');
        m_need = 0;
        m_fresh = false;
        m_space = false;
    }

    void writePrefix()
    {
        for (Container &c : m_containers) {
            if (c.quote)
                m_out += QLatin1String("> ");
            else if (c.begun)
                m_out += QString(c.marker.size(), QLatin1Char(' '));
            else
                m_out += c.marker;
            c.begun = true;
        }
    }

    void openItem()
    {
        if (m_inCell) {
            m_space = true;
            return;
        }
        if (m_lists.isEmpty())
            m_lists.append({false, 1, -1, true, true});
        closeItem();
        List &list = m_lists.last();
        closeMarksTo(0);
        m_space = false;
        m_breaks = 0;
        // The items of a list stay together, whatever paragraphs they hold.
        if (!list.first)
            m_need = 1;
        else if (!m_fresh)
            m_need = std::max(m_need, 1);
        list.first = false;
        const QString marker = list.ordered ? QString::number(list.next) + QLatin1String(". ") : QStringLiteral("- ");
        ++list.next;
        if (m_containers.size() >= kMarkdownDepth)
            return;
        list.container = m_containers.size();
        m_containers.append({false, marker, false});
        m_fresh = true;
    }

    void closeItem()
    {
        if (m_lists.isEmpty() || m_lists.last().container < 0)
            return;
        closeMarksTo(0);
        m_containers.resize(std::min(m_containers.size(), m_lists.last().container));
        m_lists.last().container = -1;
        m_space = false;
        m_breaks = 0;
        m_fresh = false;
        m_need = std::max(m_need, 1);
    }

    void closeCell()
    {
        if (!m_inCell)
            return;
        if (m_code > 0)
            inlineCode();
        closeMarksTo(0);
        m_cellChars += m_cell.size();
        m_row.append(m_cell);
        m_cell.clear();
        m_inCell = false;
        m_space = false;
    }

    void closeRow()
    {
        closeCell();
        if (!m_row.isEmpty())
            m_rows.append(m_row);
        m_row.clear();
    }

    // The table, once it is whole: its first row is the heading GitHub's tables need, as wide as the widest row.
    void table()
    {
        closeRow();
        const QList<QStringList> rows = std::exchange(m_rows, {});
        m_cellChars = 0;
        qsizetype columns = 0;
        for (const QStringList &row : rows)
            columns = std::max(columns, row.size());
        if (columns == 0)
            return;
        breakBlock(2);
        m_heading = 0; // left open before it or in a cell
        for (qsizetype r = 0; r < rows.size() && withinCap(); ++r) {
            newLine();
            QStringList cells = rows.at(r);
            if (r == 0)
                cells.resize(columns);
            m_out += QLatin1String("| ") + cells.join(QLatin1String(" | ")) + QLatin1String(" |");
            m_need = 1;
            if (r == 0) {
                newLine();
                m_out += QLatin1Char('|') + QStringLiteral(" --- |").repeated(columns);
                m_need = 1;
            }
        }
        m_need = 2;
    }

    void picture(const Tag &tag)
    {
        const QString alt = tag.alt.simplified();
        const QString from = target(tag.src);
        if (from.isEmpty()) {
            if (!alt.isEmpty())
                text(alt);
            return;
        }
        startText();
        sink() += QLatin1String("![");
        escaped(alt, false);
        sink() += QLatin1String("](") + from + QLatin1Char(')');
    }

    void inlineCode()
    {
        m_code = 0;
        const QString code = std::exchange(m_raw, {});
        const bool after = std::exchange(m_space, std::exchange(m_spaceBeforeCode, false));
        if (!code.isEmpty()) {
            startText();
            const QString fence(longestRun(code, QLatin1Char('`')) + 1, QLatin1Char('`'));
            const QString pad = code.startsWith(QLatin1Char('`')) || code.endsWith(QLatin1Char('`')) ? QStringLiteral(" ") : QString();
            QString body = code;
            if (m_inCell)
                body.replace(QLatin1Char('|'), QLatin1String("\\|"));
            sink() += fence + pad + body + pad + fence;
        }
        m_space = m_space || after;
    }

    void fencedBlock()
    {
        m_pre = 0;
        QString code = std::exchange(m_raw, {});
        code.replace(QLatin1String("\r\n"), QLatin1String("\n"));
        if (code.startsWith(QLatin1Char('\n')))
            code.remove(0, 1);
        while (code.endsWith(QLatin1Char('\n')))
            code.chop(1);
        if (code.trimmed().isEmpty())
            return;
        const QString fence(std::max<qsizetype>(3, longestRun(code, QLatin1Char('`')) + 1), QLatin1Char('`'));
        newLine();
        m_out += fence;
        for (const QStringView line : QStringView(code).split(QLatin1Char('\n'))) {
            m_out += QLatin1Char('\n');
            writePrefix();
            m_out += line;
            if (!withinCap())
                return;
        }
        m_out += QLatin1Char('\n');
        writePrefix();
        m_out += fence;
        breakBlock(2);
    }

    // Whether the '&' at `i` starts what Markdown reads as an entity ("&copy;", "&#65;"): not the one of "R&D".
    static bool startsEntity(QStringView word, qsizetype i)
    {
        const QStringView rest = word.sliced(i + 1).left(33); // the longest name has 31 letters
        const qsizetype end = rest.indexOf(QLatin1Char(';'));
        return end > 0 && std::all_of(rest.begin(), rest.begin() + end, [](QChar c) { return isAsciiLetter(c) || isDigit(c) || c == QLatin1Char('#'); });
    }

    // A word, with a backslash before what Markdown would read as its own sign.
    void escaped(QStringView word, bool lineStart)
    {
        if (word.isEmpty())
            return;
        QString &out = sink();
        const bool alone = std::all_of(word.begin(), word.end(), [&word](QChar c) { return c == word.front(); }); // "#", "-", "==="
        const auto at = [&word](qsizetype i) { return i >= 0 && i < word.size() ? word.at(i) : QChar(); };
        qsizetype number = 0; // "1." and "1)" start a numbered list
        if (lineStart) {
            while (number < word.size() && isDigit(word.at(number)))
                ++number;
            if (number == 0 || number > 9 || !(at(number) == QLatin1Char('.') || at(number) == QLatin1Char(')')) || number + 1 < word.size())
                number = 0;
        }
        for (qsizetype i = 0; i < word.size(); ++i) {
            const QChar c = word.at(i);
            bool sign = false;
            switch (c.unicode()) {
            case '\\':
            case '`':
            case '*':
            case '[':
            case ']':
                sign = true;
                break;
            case '_': // inside a word (a_name) it is a letter
                sign = !(at(i - 1).isLetterOrNumber() && at(i + 1).isLetterOrNumber());
                break;
            case '<':
                sign = isAsciiLetter(at(i + 1)) || at(i + 1) == QLatin1Char('/') || at(i + 1) == QLatin1Char('!');
                break;
            case '&':
                sign = startsEntity(word, i);
                break;
            case '~':
                sign = at(i + 1) == QLatin1Char('~') || at(i - 1) == QLatin1Char('~') || (lineStart && i == 0);
                break;
            case '|':
                sign = m_inCell;
                break;
            case '>':
                sign = lineStart && i == 0;
                break;
            case '#':
            case '+':
            case '-':
            case '=':
                sign = lineStart && i == 0 && alone;
                break;
            case '.':
            case ')':
                sign = number > 0 && i == number;
                break;
            }
            if (sign)
                out += QLatin1Char('\\');
            out += c;
        }
    }

    QString m_out;
    int m_need = 0; // the lines to begin before the next text: 0 none, 1 a new line, 2 a new paragraph
    int m_breaks = 0; // the <br> since the last text
    bool m_space = false; // a space waits for the next text
    bool m_fresh = false; // a quote or an item has begun and holds no text yet
    int m_heading = 0;
    QList<Marked> m_wanted; // the marks the elements ask for, in their order
    QList<Marked> m_written; // the marks written and not ended
    QList<bool> m_elements[3]; // the open elements of each kind of emphasis: whether each one added its mark
    int m_links = 0;
    QVarLengthArray<Container, kMarkdownDepth> m_containers;
    QList<List> m_lists;
    // Code being read (inline or a block): as it is, never escaped.
    int m_code = 0;
    int m_pre = 0;
    QString m_raw;
    bool m_spaceBeforeCode = false;
    // The outermost table: its rows, then the row and the cell being read.
    int m_tables = 0;
    bool m_inCell = false;
    QString m_cell;
    QStringList m_row;
    QList<QStringList> m_rows;
    qsizetype m_cellChars = 0;
};
} // namespace

bool formFromName(const QByteArray &name, Form *form)
{
    static const QHash<QByteArray, Form> names = {{"one-line", Form::OneLine}, {"upper", Form::UpperCase}, {"lower", Form::LowerCase},
                                                  {"markdown", Form::Markdown}, {"json", Form::Json}};
    const auto it = names.constFind(name);
    if (it == names.cend())
        return false;
    *form = it.value();
    return true;
}

QString oneLine(const QString &text)
{
    QString out;
    out.reserve(text.size());
    for (qsizetype i = 0; i < text.size();) {
        if (!isLineBreak(text.at(i))) {
            out += text.at(i++);
            continue;
        }
        // The line's end with the spaces around it, blank lines included, is one space.
        while (i < text.size() && text.at(i).isSpace())
            ++i;
        while (!out.isEmpty() && out.back().isSpace())
            out.chop(1);
        if (!out.isEmpty() && i < text.size())
            out += QLatin1Char(' ');
    }
    return out.trimmed();
}

FormResult indentJson(const QString &text, QString *out)
{
    // Rewritten from the text itself, never through a parsed document: the order of the keys, the numbers' digits and the
    // strings' escapes stay as they were copied.
    enum class Want { Value, ValueOrEnd, Key, KeyOrEnd, Colon, CommaOrEnd };
    Want want = Want::Value;
    QByteArray open; // '{' and '[' not closed yet
    QString result;
    result.reserve(text.size() * 2);
    const auto line = [&result, &open] {
        result += QLatin1Char('\n');
        result += QString(2 * open.size(), QLatin1Char(' '));
    };
    qsizetype i = text.startsWith(QChar(0xFEFF)) ? 1 : 0;
    bool done = false;
    while (i < text.size()) {
        const QChar c = text.at(i);
        if (c == QLatin1Char(' ') || c == QLatin1Char('\t') || c == QLatin1Char('\n') || c == QLatin1Char('\r')) {
            ++i;
            continue;
        }
        if (done)
            return FormResult::NotJson;
        if (result.size() > kFormCap)
            return FormResult::Unavailable;
        const bool ends = c == QLatin1Char('}') || c == QLatin1Char(']');
        if (ends) {
            const bool object = c == QLatin1Char('}');
            const bool empty = want == (object ? Want::KeyOrEnd : Want::ValueOrEnd);
            if (open.isEmpty() || open.back() != (object ? '{' : '[') || !(empty || want == Want::CommaOrEnd))
                return FormResult::NotJson;
            open.chop(1);
            if (!empty)
                line();
            result += c;
            ++i;
            want = Want::CommaOrEnd;
            done = open.isEmpty();
            continue;
        }
        switch (want) {
        case Want::Colon:
            if (c != QLatin1Char(':'))
                return FormResult::NotJson;
            result += QLatin1String(": ");
            ++i;
            want = Want::Value;
            break;
        case Want::CommaOrEnd:
            if (c != QLatin1Char(','))
                return FormResult::NotJson;
            result += c;
            line();
            ++i;
            want = open.back() == '{' ? Want::Key : Want::Value;
            break;
        case Want::Key:
        case Want::KeyOrEnd: {
            const qsizetype end = c == QLatin1Char('"') ? jsonStringEnd(text, i) : -1;
            if (end < 0)
                return FormResult::NotJson;
            if (want == Want::KeyOrEnd)
                line();
            result += QStringView(text).sliced(i, end - i);
            i = end;
            want = Want::Colon;
            break;
        }
        case Want::Value:
        case Want::ValueOrEnd:
            if (want == Want::ValueOrEnd)
                line();
            if (c == QLatin1Char('{') || c == QLatin1Char('[')) {
                if (open.size() >= kJsonDepth)
                    return FormResult::Unavailable;
                open += char(c.unicode());
                result += c;
                ++i;
                want = c == QLatin1Char('{') ? Want::KeyOrEnd : Want::ValueOrEnd;
                break;
            }
            const qsizetype end = jsonScalarEnd(text, i);
            if (end < 0)
                return FormResult::NotJson;
            result += QStringView(text).sliced(i, end - i);
            i = end;
            want = Want::CommaOrEnd;
            done = open.isEmpty();
            break;
        }
    }
    if (!done)
        return FormResult::NotJson;
    *out = result;
    return FormResult::Ok;
}

FormResult htmlToMarkdown(const QByteArray &html, QString *out)
{
    QString text;
    if (!decodeHtml(html, &text))
        return FormResult::Unavailable;
    MarkdownWriter writer;
    const qsizetype n = text.size();
    // One pass; every search starts where the previous one stopped, so the cost is linear in the input.
    for (qsizetype i = 0; i < n && writer.withinCap();) {
        const QChar next = i + 1 < n ? text.at(i + 1) : QChar();
        if (text.at(i) == QLatin1Char('<') && (next == QLatin1Char('!') || next == QLatin1Char('?'))) {
            const bool comment = QStringView(text).sliced(i).startsWith(QLatin1String("<!--"));
            const QLatin1String mark = comment ? QLatin1String("-->") : QLatin1String(">");
            const qsizetype end = text.indexOf(mark, i + (comment ? 4 : 2));
            i = end < 0 ? n : end + mark.size();
            continue;
        }
        if (text.at(i) == QLatin1Char('<') && (isAsciiLetter(next) || (next == QLatin1Char('/') && i + 2 < n && isAsciiLetter(text.at(i + 2))))) {
            Tag tag;
            if (!readTag(text, i, &tag))
                break;
            if (tag.closing) {
                writer.close(tag.name);
            } else if (tag.name == QLatin1String("script") || tag.name == QLatin1String("style") || tag.name == QLatin1String("title")) {
                const qsizetype end = text.indexOf(QLatin1String("</") + tag.name, i, Qt::CaseInsensitive);
                i = end < 0 ? n : end; // its closing tag is read as one that says nothing
            } else {
                writer.open(tag);
            }
            continue;
        }
        const qsizetype from = i;
        const qsizetype end = text.indexOf(QLatin1Char('<'), i + 1);
        i = end < 0 ? n : end;
        writer.text(decoded(QStringView(text).sliced(from, i - from)));
    }
    if (!writer.withinCap())
        return FormResult::Unavailable;
    const QString markdown = writer.finish();
    if (markdown.isEmpty() || markdown.size() > kFormCap)
        return FormResult::Unavailable;
    *out = markdown;
    return FormResult::Ok;
}

FormResult toForm(const Item &item, Form form, QString *out)
{
    if (item.kind != Kind::Text)
        return FormResult::Unavailable;
    switch (form) {
    case Form::OneLine:
        *out = oneLine(item.plain);
        return FormResult::Ok;
    case Form::UpperCase:
        *out = item.plain.toUpper();
        return FormResult::Ok;
    case Form::LowerCase:
        *out = item.plain.toLower();
        return FormResult::Ok;
    case Form::Json:
        return indentJson(item.plain, out);
    case Form::Markdown:
        for (const Part &part : item.parts) {
            if (part.mime == "text/html")
                return htmlToMarkdown(part.data, out);
        }
        return FormResult::Unavailable;
    }
    return FormResult::Unavailable;
}
} // namespace ClipLogic
