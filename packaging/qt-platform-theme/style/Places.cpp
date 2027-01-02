#include "Places.hpp"

#include "QtStyleTokens.hpp"

#include <QtWidgets/QMainWindow>
#include <QtWidgets/QSplitter>
#include <QtWidgets/QStyleOption>
#include <QtWidgets/QWidget>

namespace grassfield::qtstyle {

bool isPane(const QWidget *w)
{
    if (w == nullptr || w->isWindow())
        return false;
    const QWidget *window = w->window();
    for (const QWidget *at = w; at != nullptr && !at->isWindow(); at = at->parentWidget()) {
        const int left = at->mapTo(window, QPoint()).x();
        if (left <= 0 || left + at->width() >= window->width())
            return true;
        // Up through what it fills, or stands in side by side with its neighbours.
        const QWidget *parent = at->parentWidget();
        if (qobject_cast<const QMainWindow *>(parent) != nullptr)
            return true;
        if (qobject_cast<const QSplitter *>(parent) == nullptr && at->width() < parent->width())
            return false;
    }
    return false;
}

bool isQml(const QStyleOption *option)
{
    return option->styleObject != nullptr && !option->styleObject->isWidgetType();
}

QFont titleFont(const QFont &font)
{
    QFont title = font;
    title.setWeight(QFont::Weight(tokens::titleWeight));
    return title;
}

QFont captionFont(const QFont &font)
{
    constexpr double share = double(tokens::captionSize) / tokens::menuSize;
    QFont caption = titleFont(font);
    if (font.pointSizeF() > 0)
        caption.setPointSizeF(font.pointSizeF() * share);
    else
        caption.setPixelSize(qRound(font.pixelSize() * share));
    return caption;
}

} // namespace grassfield::qtstyle
