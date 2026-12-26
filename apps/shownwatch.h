// Whether a window is really on screen, from what the compositor sends. Shared by Activity (which samples only then: AM8, AD35) and
// the Viewer (which keeps the displays on for a film or a slideshow only then).
//
// A window is on screen when it is visible, exposed and not minimized. Hyprland suspends every window whose workspace is not shown
// (xdg_toplevel's `suspended` state; Grassfield's minimize moves the window to special:minimized), and Qt's Wayland client then
// reports the window not exposed. Qt's Minimized state is for the platforms that keep it: on Wayland Qt reverts it at once.
// Qt also reports a window not exposed when one frame comes more than 100 ms late (its frame callback timeout), as happens for each
// frame on an overloaded computer: a window is off screen only once it has been so for kAwayMs without a break. A window hidden or
// minimized is off screen at once.
#pragma once

#include <QEvent>
#include <QObject>
#include <QTimer>
#include <QWindow>

#include <functional>

namespace grassfield::apps {

constexpr int kAwayMs = 3000;

// `shown` is called with the window's state, at once and at each change of what the compositor says.
class ShownWatch : public QObject
{
public:
    ShownWatch(QWindow *window, std::function<void(bool)> shown, int awayMs = kAwayMs)
        : QObject(window)
        , m_window(window)
        , m_shown(std::move(shown))
    {
        m_away.setSingleShot(true);
        m_away.setInterval(awayMs);
        connect(&m_away, &QTimer::timeout, this, [this] { say(false); });
        window->installEventFilter(this);
        connect(window, &QWindow::visibilityChanged, this, [this] { update(); });
        update();
    }

    bool eventFilter(QObject *watched, QEvent *event) override
    {
        if (watched == m_window && (event->type() == QEvent::Expose || event->type() == QEvent::Show || event->type() == QEvent::Hide))
            QMetaObject::invokeMethod(this, [this] { update(); }, Qt::QueuedConnection);
        return false;
    }

private:
    void update()
    {
        if (!m_window->isVisible() || m_window->visibility() == QWindow::Minimized) {
            say(false);
        } else if (m_window->isExposed()) {
            say(true);
        } else if (!m_said) { // not seen yet: it is not on screen
            say(false);
        } else if (!m_away.isActive()) {
            m_away.start();
        }
    }
    void say(bool shown)
    {
        m_away.stop();
        m_said = shown;
        m_shown(shown);
    }

    QWindow *m_window;
    std::function<void(bool)> m_shown;
    QTimer m_away;
    bool m_said = false;
};

} // namespace grassfield::apps
