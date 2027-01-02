#pragma once

// The widget style of Qt Widgets and KDE apps in a Grassfield session (ADR-0129): the shapes of Grassfield.Ui's controls, from the tokens, over
// Fusion, which draws what is not here. Public API only. It is loaded in an application that is not ours: no file, no bus, no timer but a wait's,
// no widget changed but by what polish() sets and unpolish() gives back (and the weight of KDE's page lists, which KDE leaves to the style). KDE's QML apps draw with it too, without any widget.
#include "Inks.hpp"
#include "Paint.hpp"

#include <QtCore/QBasicTimer>
#include <QtCore/QElapsedTimer>
#include <QtCore/QList>
#include <QtCore/QPointer>
#include <QtWidgets/QProxyStyle>
#include <QtWidgets/QStyleOption>

class QFocusFrame;

namespace grassfield::qtstyle {

class GrassfieldStyle : public QProxyStyle {
    Q_OBJECT

public:
    GrassfieldStyle();
    ~GrassfieldStyle() override;

    void drawPrimitive(PrimitiveElement element, const QStyleOption *option, QPainter *painter, const QWidget *widget = nullptr) const override;
    void drawControl(ControlElement element, const QStyleOption *option, QPainter *painter, const QWidget *widget = nullptr) const override;
    void drawComplexControl(ComplexControl control, const QStyleOptionComplex *option, QPainter *painter, const QWidget *widget = nullptr) const override;
    QRect subElementRect(SubElement element, const QStyleOption *option, const QWidget *widget = nullptr) const override;
    QRect subControlRect(ComplexControl control, const QStyleOptionComplex *option, SubControl subControl, const QWidget *widget = nullptr) const override;
    QSize sizeFromContents(ContentsType type, const QStyleOption *option, const QSize &size, const QWidget *widget = nullptr) const override;
    int pixelMetric(PixelMetric metric, const QStyleOption *option = nullptr, const QWidget *widget = nullptr) const override;
    int styleHint(StyleHint hint, const QStyleOption *option = nullptr, const QWidget *widget = nullptr, QStyleHintReturn *returnData = nullptr) const override;
    QIcon standardIcon(StandardPixmap icon, const QStyleOption *option = nullptr, const QWidget *widget = nullptr) const override;

    using QProxyStyle::polish;
    using QProxyStyle::unpolish;
    void polish(QPalette &palette) override;
    void polish(QWidget *widget) override;
    void unpolish(QWidget *widget) override;
    void polish(QApplication *app) override;
    void unpolish(QApplication *app) override;
    bool eventFilter(QObject *watched, QEvent *event) override;

protected:
    bool event(QEvent *event) override;
    void timerEvent(QTimerEvent *event) override;

private:
    // Buttons.cpp
    void drawButton(const QStyleOptionButton *o, QPainter *p, const QWidget *w) const;
    void drawButtonLabel(const QStyleOptionButton *o, QPainter *p, const QWidget *w) const;
    void drawToolButton(const QStyleOptionToolButton *o, QPainter *p, const QWidget *w) const;
    void drawToolPlate(const QStyleOption *o, QPainter *p) const;
    void drawBox(const QStyleOption *o, QPainter *p, const QWidget *w, bool round, bool onRow) const;
    void drawBoxLabel(ControlElement element, const QStyleOptionButton *o, QPainter *p, const QWidget *w) const;
    // Fields.cpp
    void drawField(const QStyleOption *o, QPainter *p, const QWidget *w) const;
    void drawSpinBox(const QStyleOptionSpinBox *o, QPainter *p, const QWidget *w) const;
    void drawComboBox(const QStyleOptionComboBox *o, QPainter *p, const QWidget *w) const;
    void drawComboLabel(const QStyleOptionComboBox *o, QPainter *p, const QWidget *w) const;
    // Ranges.cpp
    void drawSlider(const QStyleOptionSlider *o, QPainter *p, const QWidget *w) const;
    void drawScrollBar(const QStyleOptionSlider *o, QPainter *p) const;
    void drawProgress(const QStyleOptionProgressBar *o, QPainter *p, const QWidget *w) const;
    QRect progressPart(const QStyleOptionProgressBar *o, bool label) const;
    QRect sliderPart(const QStyleOptionSlider *o, SubControl part) const;
    void drawKnob(const QStyleOptionSlider *o, QPainter *p, const QRectF &knob, SubControl part, const QWidget *w) const;
    void drawDial(const QStyleOptionSlider *o, QPainter *p, const QWidget *w) const;
    QRect dialKnob(const QStyleOptionSlider *o) const;
    QRect scrollBarPart(const QStyleOptionSlider *o, SubControl part) const;
    void followWait(QObject *bar) const;
    // Menus.cpp
    void drawMenuItem(const QStyleOptionMenuItem *o, QPainter *p, const QWidget *w) const;
    void drawMenuBarItem(const QStyleOptionMenuItem *o, QPainter *p, const QWidget *w) const;
    void drawMenuPanel(const QStyleOption *o, QPainter *p, const QWidget *w) const;
    QSize menuItemSize(const QStyleOptionMenuItem *o, const QSize &size, const QWidget *w) const;
    // Tabs.cpp
    void drawTab(const QStyleOptionTab *o, QPainter *p) const;
    void drawTabLabel(const QStyleOptionTab *o, QPainter *p, const QWidget *w) const;
    // Views.cpp
    void drawRow(const QStyleOptionViewItem *o, QPainter *p, const QWidget *w, bool branch) const;
    void drawItem(const QStyleOptionViewItem *o, QPainter *p, const QWidget *w) const;
    void drawHeader(const QStyleOptionHeader *o, QPainter *p) const;
    void drawFrame(const QStyleOption *o, QPainter *p, const QWidget *w) const;
    void drawGroupTitle(const QStyleOptionComplex *o, QPainter *p, const QWidget *w) const;
    void showShortcuts(QWidget *window, bool shown);
    void drawDivider(const QStyleOption *o, QPainter *p, bool upright) const;
    // FocusRing.cpp: the ring round the control that has the keyboard.
    struct Shape {
        QRect rect;
        qreal radius = 0;
    };
    Shape focusShape(const QWidget *w) const;
    Shape ringShape(const QFocusFrame *frame) const;
    void focusIn(QWidget *w, Qt::FocusReason reason);
    void focusOut(Qt::FocusReason reason);
    void leave();   // no control shows the keyboard
    void unframe(); // no ring round a control
    bool showsInside(const QWidget *w) const;
    void drawFocusRect(const QStyleOption *o, QPainter *p, const QWidget *w) const;
    QRegion focusMask(const QWidget *frame) const;
    void drawFocusFrame(const QStyleOption *o, QPainter *p, const QWidget *w) const;

    // A progress bar without an end on the screen, and the frames since it painted itself as one.
    struct Wait {
        QPointer<QObject> bar;
        mutable int unpainted = 0;
    };
    mutable QList<Wait> m_waiting;
    mutable QBasicTimer m_waitTimer;
    mutable QElapsedTimer m_waitClock;
    QPointer<QFocusFrame> m_ring;
    QPointer<QWidget> m_keyboardAt; // the control that shows the keyboard, with that ring or inside itself
    QPointer<QWidget> m_ringBefore; // what it was when its window lost the keyboard, or a menu or a panel took it
    QList<QMetaObject::Connection> m_ringMoves;
    bool m_altHeld = false;
};

// What others keep round their text whatever the style: QLineEdit at both sides (qlineedit_p.h, horizontalMargin), a tool tip on its four
// (qtooltip.cpp), and a KDE QML spin box above and under it, beside the pixel it counts itself (qqc2-desktop-style, SpinBox.qml). And the frame for which
// the list of pages of KDE's settings windows is made wide enough: wider, it scrolls from side to side (kpageview_p.cpp, updateWidth).
inline constexpr int kLineEditMargin = 2;
inline constexpr int kTipMargin = 1;
inline constexpr int kQmlFieldPadding = 5;
inline constexpr int kPageListFrame = 2;

// The option of a control that is drawn dimmed: as if it were enabled, its colours the palette's own.
template <typename Option> Option undimmed(const Option &option)
{
    Option o(option);
    o.state |= QStyle::State_Enabled;
    o.palette.setCurrentColorGroup(option.state & QStyle::State_Active ? QPalette::Active : QPalette::Inactive);
    return o;
}

// Whether the keyboard shows where it is, on a control without a widget.
inline bool keyboardHere(const QStyleOption *o)
{
    return (o->state & QStyle::State_HasFocus) && (o->state & QStyle::State_KeyboardFocusChange);
}

} // namespace grassfield::qtstyle
