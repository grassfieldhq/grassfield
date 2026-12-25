// Keys and pointer events as the bytes the program in a pane asked for (docs/specs/terminal.md TM12, TM13). The encodings are the
// engine's; what is ours is to say, from a Qt event, which key was struck, what it would type and what already went into that.
// Every call reads the program's modes: hold the session (Session::Hold) around it.
#pragma once

#include <QByteArray>
#include <QKeyEvent>
#include <QPointF>
#include <ghostty/vt.h>

namespace terminal {

class Input
{
public:
    Input();
    ~Input();
    Input(const Input &) = delete;
    Input &operator=(const Input &) = delete;

    QByteArray key(GhosttyTerminal engine, const QKeyEvent &event, bool press);
    // One of the arrow keys, for a wheel that moves a full-screen program's own view.
    QByteArray arrow(GhosttyTerminal engine, GhosttyKey key);
    // `size`: the surface in device pixels; `position` in it. A wheel notch is a press of its button (4 to 7).
    QByteArray pointer(GhosttyTerminal engine, GhosttyMouseAction action, GhosttyMouseButton button, Qt::KeyboardModifiers modifiers, QPointF position, bool held,
                       const GhosttyMouseEncoderSize &size);

    // The key struck: what it does for keys that type nothing (so a remapped one is followed), its place for the others.
    static GhosttyKey physicalKey(const QKeyEvent &event);
    static GhosttyMods modifiers(Qt::KeyboardModifiers modifiers);

private:
    QByteArray encode(GhosttyTerminal engine);

    GhosttyKeyEncoder m_keys = nullptr;
    GhosttyKeyEvent m_key = nullptr;
    GhosttyMouseEncoder m_mouse = nullptr;
    GhosttyMouseEvent m_pointer = nullptr;
};

} // namespace terminal
