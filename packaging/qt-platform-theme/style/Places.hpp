#pragma once

// Where a control is in its window, and the titles of the groups: what several parts of the style ask (ADR-0129).
#include <QtGui/QFont>

class QStyleOption;
class QWidget;

namespace grassfield::qtstyle {

// A frame that fills its window from side to side, or is a pane beside others that do: it has no box of its own.
bool isPane(const QWidget *w);
// Whether the control is one of a QML app: KDE's desktop style draws its controls with the widget style, and hands no widget.
bool isQml(const QStyleOption *option);
// A font at the weight of the titles: a group's, a menu's section (SectionHeader.qml, MenuHeader.qml).
QFont titleFont(const QFont &font);
// The same, smaller: a section's name in a menu (MenuHeader.qml).
QFont captionFont(const QFont &font);

} // namespace grassfield::qtstyle
