#pragma once

// A pointer and two keyboards that exist only in this program, given to the compositor: Hyprland's (and wlroots') virtual pointer and
// virtual keyboard protocols (CN-20). Nothing is read from the person's own but the layout of their keyboard and where the screens are.

#include "Typist.h"

#include <QHash>
#include <QObject>
#include <QRect>

#include <memory>

class QSocketNotifier;

namespace gf::connect {

    class VirtualInput : public QObject, public KeySink {
        Q_OBJECT

      public:
        explicit VirtualInput(QObject* parent = nullptr);
        ~VirtualInput() override;

        // Speaks to the compositor of $WAYLAND_DISPLAY. False when there is none, or when it lets no program do this.
        bool open();

        // The rectangle of every screen together, in the coordinates windows see.
        QRect screens() const { return m_screens; }

        void move(double dx, double dy);
        void moveTo(double x, double y);
        void button(uint32_t code, bool down);
        void scroll(double dx, double dy);
        // What was asked since the last one happens together.
        void done();
        // No button stays pressed.
        void releaseAll();

        void keymap(Board board, const QByteArray& text) override;
        void key(Board board, uint32_t code, bool down) override;
        void modifiers(Board board, uint32_t depressed, uint32_t group) override;

        // A wheel's notch, on the wire of KDE Connect as in Wayland.
        static constexpr double kNotch = 15;

      signals:
        void layoutChanged(const QByteArray& keymap);
        void screensChanged();
        // The compositor went away.
        void lost();

      private:
        struct Wire; // Wayland's objects
        void read();
        void flush();
        void measure();

        std::unique_ptr<Wire>            m_wire;
        std::unique_ptr<QSocketNotifier> m_notifier;
        QRect                            m_screens;
        QSet<uint32_t>                   m_buttons;
        bool                             m_broken = false;

        friend struct Wire;
    };

} // namespace gf::connect
