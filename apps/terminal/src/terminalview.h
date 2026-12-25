// A pane on screen (docs/specs/terminal.md TM7 to TM16): draws a session and gives its program the keyboard and the pointer. It
// decides nothing for the person: a paste, a link, a menu or the end of the pane are asked of the interface with signals.
//
// The rows are built in updatePolish(), on the interface thread, from a copy of the screen, and only those that changed; the
// scene graph then copies them (GridNode). An idle pane has no timer and draws nothing.
#pragma once

#include "gridbuilder.h"
#include "gridnode.h"
#include "input.h"
#include "session.h"

#include <QColor>
#include <QElapsedTimer>
#include <QPointer>
#include <QQuickItem>
#include <QSet>
#include <QTimer>
#include <QVariantAnimation>

namespace terminal {

class TerminalView : public QQuickItem
{
    Q_OBJECT
    Q_PROPERTY(terminal::Session *session READ session WRITE setSession NOTIFY sessionChanged)
    // The text: families in order of preference, sizes in the item's units.
    Q_PROPERTY(QStringList families READ families WRITE setFamilies NOTIFY styleChanged)
    Q_PROPERTY(qreal fontSize READ fontSize WRITE setFontSize NOTIFY styleChanged)
    Q_PROPERTY(qreal lineHeight READ lineHeight WRITE setLineHeight NOTIFY styleChanged)
    Q_PROPERTY(bool ligatures READ ligatures WRITE setLigatures NOTIFY styleChanged)
    Q_PROPERTY(qreal padding READ padding WRITE setPadding NOTIFY styleChanged)
    Q_PROPERTY(qreal cursorThickness READ cursorThickness WRITE setCursorThickness NOTIFY styleChanged) // of a bar or an underline
    // The colours that are not the program's (those are the session's: Session::setColors).
    Q_PROPERTY(QColor cursorTextColor READ cursorTextColor WRITE setCursorTextColor NOTIFY styleChanged)
    Q_PROPERTY(QColor selectionColor READ selectionColor WRITE setSelectionColor NOTIFY styleChanged)
    Q_PROPERTY(QColor selectedTextColor READ selectedTextColor WRITE setSelectedTextColor NOTIFY styleChanged) // transparent: the text's own
    Q_PROPERTY(QColor matchColor READ matchColor WRITE setMatchColor NOTIFY styleChanged)
    Q_PROPERTY(QColor currentMatchColor READ currentMatchColor WRITE setCurrentMatchColor NOTIFY styleChanged)
    Q_PROPERTY(QColor matchTextColor READ matchTextColor WRITE setMatchTextColor NOTIFY styleChanged)
    Q_PROPERTY(QColor currentMatchTextColor READ currentMatchTextColor WRITE setCurrentMatchTextColor NOTIFY styleChanged)
    Q_PROPERTY(qreal faint READ faint WRITE setFaint NOTIFY styleChanged)
    Q_PROPERTY(qreal contrast READ contrast WRITE setContrast NOTIFY styleChanged)
    Q_PROPERTY(qreal namedContrast READ namedContrast WRITE setNamedContrast NOTIFY styleChanged)
    // False under Reduce Motion: nothing blinks, images stand still, scrolling settles at once.
    Q_PROPERTY(bool motion READ motion WRITE setMotion NOTIFY styleChanged)
    Q_PROPERTY(int settleDuration READ settleDuration WRITE setSettleDuration NOTIFY styleChanged)
    Q_PROPERTY(int columns READ columns NOTIFY gridChanged)
    Q_PROPERTY(int rows READ rows NOTIFY gridChanged)
    Q_PROPERTY(qreal cellWidth READ cellWidth NOTIFY gridChanged)
    Q_PROPERTY(qreal cellHeight READ cellHeight NOTIFY gridChanged)
    // The part of the history in view, from 0 to 1; a size of 1 has nothing to scroll.
    Q_PROPERTY(qreal scrollPosition READ scrollPosition NOTIFY scrollChanged)
    Q_PROPERTY(qreal scrollSize READ scrollSize NOTIFY scrollChanged)
    Q_PROPERTY(bool following READ following NOTIFY scrollChanged) // the last lines are in view
    Q_PROPERTY(QString link READ link NOTIFY linkChanged) // the address under the pointer while Ctrl is held, as it may be shown
    Q_PROPERTY(QColor ground READ ground NOTIFY groundChanged)
    // The cursor as it is drawn, in the item (empty while there is none), and its shape by the numbers a shader knows: 0 block,
    // 1 outline, 2 bar, 3 underline.
    Q_PROPERTY(QRectF cursorSpot READ cursorSpot NOTIFY cursorMoved)
    Q_PROPERTY(int cursorShape READ cursorShape NOTIFY cursorMoved)

public:
    explicit TerminalView(QQuickItem *parent = nullptr);
    ~TerminalView() override;
    static void registerType(); // TerminalView in the QML module Grassfield.Terminal, with its text for screen readers

    Session *session() const { return m_session; }
    void setSession(Session *session);

    QStringList families() const { return m_font.families; }
    qreal fontSize() const { return m_fontSize; }
    qreal lineHeight() const { return m_font.lineHeight; }
    bool ligatures() const { return m_font.ligatures; }
    qreal padding() const { return m_padding; }
    qreal cursorThickness() const { return m_cursorThickness; }
    QColor cursorTextColor() const { return m_cursorText; }
    QColor selectionColor() const { return m_selection; }
    QColor selectedTextColor() const { return m_selectedText; }
    QColor matchColor() const { return m_match; }
    QColor currentMatchColor() const { return m_currentMatch; }
    QColor matchTextColor() const { return m_matchText; }
    QColor currentMatchTextColor() const { return m_currentMatchText; }
    qreal faint() const { return m_colors.faint; }
    qreal contrast() const { return m_colors.contrast; }
    qreal namedContrast() const { return m_colors.namedContrast; }
    bool motion() const { return m_motion; }
    int settleDuration() const { return m_settleDuration; }
    void setFamilies(const QStringList &v) { change(m_font.families, v, true); }
    void setFontSize(qreal v) { change(m_fontSize, v, true); }
    void setLineHeight(qreal v) { change(m_font.lineHeight, double(v), true); }
    void setLigatures(bool v) { change(m_font.ligatures, v, true); }
    void setPadding(qreal v) { change(m_padding, v, true); }
    void setCursorThickness(qreal v) { change(m_cursorThickness, v, false); }
    void setCursorTextColor(const QColor &v) { change(m_cursorText, v, false); }
    void setSelectionColor(const QColor &v) { change(m_selection, v, false); }
    void setSelectedTextColor(const QColor &v) { change(m_selectedText, v, false); }
    void setMatchColor(const QColor &v) { change(m_match, v, false); }
    void setCurrentMatchColor(const QColor &v) { change(m_currentMatch, v, false); }
    void setMatchTextColor(const QColor &v) { change(m_matchText, v, false); }
    void setCurrentMatchTextColor(const QColor &v) { change(m_currentMatchText, v, false); }
    void setFaint(qreal v) { change(m_colors.faint, double(v), false); }
    void setContrast(qreal v) { change(m_colors.contrast, double(v), false); }
    void setNamedContrast(qreal v) { change(m_colors.namedContrast, double(v), false); }
    void setMotion(bool v) { change(m_motion, v, false); }
    void setSettleDuration(int v) { change(m_settleDuration, v, false); }

    int columns() const { return m_columns; }
    int rows() const { return m_lines; }
    qreal cellWidth() const { return m_glyphs ? m_glyphs->cellWidth / m_ratio : 0; }
    qreal cellHeight() const { return m_glyphs ? m_glyphs->cellHeight / m_ratio : 0; }
    qreal scrollPosition() const { return m_position; }
    qreal scrollSize() const { return m_extent; }
    bool following() const { return m_following; }
    QString link() const;
    QColor ground() const { return m_ground; }
    QRectF cursorSpot() const { return m_cursorSpot; }
    int cursorShape() const { return m_cursorShape; }

    Q_INVOKABLE void scrollTo(qreal position); // as scrollPosition
    Q_INVOKABLE void scrollLines(int lines);   // down when positive
    Q_INVOKABLE void scrollPages(qreal pages);
    Q_INVOKABLE void scrollToTop();
    Q_INVOKABLE void scrollToBottom();
    Q_INVOKABLE void scrollToPrompt(int prompts); // down when positive
    // The address at a point of the item, the program's own or one in the text; empty for none.
    Q_INVOKABLE QString linkAt(qreal x, qreal y) const;

    // The text for screen readers: what was last told, so that places in it stay true until the next change is told.
    const QString &spokenText() const { return m_spoken; }
    int spokenCaret() const { return m_spokenCaret; }
    QRectF cellRect(int row, int column) const; // in the item

    QVariant inputMethodQuery(Qt::InputMethodQuery query) const override;

signals:
    void sessionChanged();
    void styleChanged();
    void gridChanged();
    void scrollChanged();
    void linkChanged();
    void groundChanged();
    void cursorMoved();
    void linkActivated(const QString &address);
    void menuAsked(qreal x, qreal y);
    void pasteAsked(const QString &text); // the middle button
    void closeAsked();                    // a key, in a pane whose program has ended

protected:
    void updatePolish() override;
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &now, const QRectF &before) override;
    void itemChange(ItemChange change, const ItemChangeData &data) override;
    void keyPressEvent(QKeyEvent *event) override { key(event, true); }
    void keyReleaseEvent(QKeyEvent *event) override { key(event, false); }
    void inputMethodEvent(QInputMethodEvent *event) override;
    void focusInEvent(QFocusEvent *event) override;
    void focusOutEvent(QFocusEvent *event) override;
    void mousePressEvent(QMouseEvent *event) override;
    void mouseMoveEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void mouseDoubleClickEvent(QMouseEvent *event) override { event->accept(); } // the second press said it already
    void mouseUngrabEvent() override;
    void wheelEvent(QWheelEvent *event) override;
    void hoverEnterEvent(QHoverEvent *event) override { hoverMoveEvent(event); }
    void hoverMoveEvent(QHoverEvent *event) override;
    void hoverLeaveEvent(QHoverEvent *event) override;

private:
    struct Link {
        QString address;
        QList<RowSpan> spans;
        bool operator==(const Link &o) const { return address == o.address && spans == o.spans; }
    };

    template <typename T>
    void change(T &member, const T &value, bool measures)
    {
        if (member == value)
            return;
        member = value;
        if (measures)
            m_measure = true;
        redraw();
        emit styleChanged();
    }
    void redraw(); // every row, at the next frame
    void measure();
    void forgetRows();
    void drawRows();
    void readImages(GhosttyRenderState frame);
    void copyPixels();
    void playImages();
    void setScroll(double position, double extent, bool following);
    void setBlinking(bool on);
    void key(QKeyEvent *event, bool press);
    bool adjustSelection(const QKeyEvent &event);
    void typed();
    bool toProgram(Qt::KeyboardModifiers modifiers) const; // the program asked for the pointer, and Shift does not take it back
    void report(GhosttyMouseAction action, GhosttyMouseButton button, Qt::KeyboardModifiers modifiers, QPointF position);
    QPointF gridOrigin() const;               // device pixels, from the item's corner
    QPointF inGrid(QPointF position) const;   // device pixels, from the first row in view
    QPoint cellAt(QPointF position) const;    // of the view, kept inside it
    bool gesture(GhosttySelectionGestureEventType type, QPointF position, Qt::KeyboardModifiers modifiers, quint64 timestamp);
    void endGesture();
    void scrollPixels(double down);
    void settle();
    void lookForLink(QPointF position, Qt::KeyboardModifiers modifiers);
    Link linkUnder(QPoint cell) const;
    void setLink(const Link &link);
    void updatePointer();
    void speak();

    QPointer<Session> m_session;
    std::shared_ptr<Glyphs> m_glyphs;
    GridBuilder m_builder;
    Input m_input;
    FontChoice m_font;
    qreal m_fontSize = 13, m_padding = 0, m_cursorThickness = 2;
    QColor m_cursorText = Qt::black, m_selection = Qt::gray, m_selectedText = Qt::transparent, m_match = Qt::darkYellow, m_currentMatch = Qt::yellow, m_matchText = Qt::black, m_currentMatchText = Qt::black;
    GridColors m_colors;
    bool m_motion = true;
    int m_settleDuration = 0;
    double m_ratio = 1; // device pixels in a unit of the item

    int m_columns = 0, m_lines = 0;
    std::vector<Row> m_rows; // the view's, and the one below it
    GridCursor m_cursor;
    QRectF m_cursorSpot;
    int m_cursorShape = 0;
    GridOverlay m_overlay;
    QColor m_ground = Qt::black;
    bool m_measure = true, m_all = true, m_rowsChanged = false, m_blinkTurned = false;
    QPointF m_origin;

    double m_shift = 0; // how far the rows are moved up, in device pixels, less than one row
    double m_position = 0, m_extent = 1;
    bool m_following = true;
    QTimer m_settleTimer;
    QVariantAnimation m_settling;

    QTimer m_blink;
    QElapsedTimer m_blinksSince;
    bool m_blinkOn = true, m_cursorBlinks = false, m_textBlinks = false;
    bool m_tracking = false;

    quint64 m_imagesSeen = 0;
    bool m_imagesChanged = false, m_imagesLost = false;
    QList<PlacedImage> m_images;
    QHash<quint32, QImage> m_pixels;    // for the next frame of the scene graph
    QHash<quint32, quint64> m_uploaded; // the generation it has, or will have with that frame
    QElapsedTimer m_clock;
    QTimer m_play;

    GhosttySelectionGesture m_gesture = nullptr;
    QTimer m_dragScroll;
    QPointF m_dragAt;
    Qt::KeyboardModifiers m_dragModifiers;
    bool m_selecting = false;
    Qt::MouseButtons m_reported; // pressed, as the program was told
    QSet<quint32> m_down;        // the keys the program was told are down
    QPointF m_wheel;             // what is left of the wheel's last steps
    QPointF m_hover;
    bool m_hovered = false;
    Link m_link;
    QString m_pressedLink;

    QTimer m_speech;
    QString m_spoken;
    int m_spokenCaret = -1;
    QMetaObject::Connection m_frames;
};

} // namespace terminal
