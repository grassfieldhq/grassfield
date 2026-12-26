#pragma once

// What another device types, turned into keys of this computer (docs/specs/connect.md, CN-20). The two may not have the same keyboard
// layout: what has to come out is the character that was typed there, so characters are looked for in the layout of this computer, and one
// that it cannot type goes through a second virtual keyboard whose layout is made for it. Pure: no bus, no Wayland.

#include <QByteArray>
#include <QList>
#include <QSet>
#include <QString>

#include <cstdint>
#include <memory>
#include <optional>

struct xkb_context;
struct xkb_keymap;
struct xkb_state;

namespace gf::connect {

    // Where the keys go: the session's own layout, or the one made for the characters it does not have.
    enum class Board { Session, Spare };

    class KeySink {
      public:
        virtual ~KeySink() = default;
        virtual void keymap(Board board, const QByteArray& text)                          = 0;
        virtual void key(Board board, uint32_t code, bool down)                           = 0; // an evdev code
        virtual void modifiers(Board board, uint32_t depressed, uint32_t group)           = 0;
    };

    // The keyboard described to the engine, which looks for a character in it and sends the key's code (its RemoteDesktop client): one key a
    // character, above every real key that it sends, so that nothing is lost between two layouts.
    QByteArray enginesKeymap();
    // The character of a code of that keyboard; nullopt for a real key's.
    std::optional<char32_t> characterOf(uint32_t code);

    class Typist {
      public:
        explicit Typist(KeySink& sink);
        ~Typist();

        // The layout of this computer (xkb text format 1). False when it is none, or one that this class made: the compositor gives back what a
        // virtual keyboard was told.
        bool setLayout(const QByteArray& text);
        // A computer without a keyboard: the layout of its environment (XKB_DEFAULT_LAYOUT), as libxkbcommon reads it.
        void setDefaultLayout();
        bool hasLayout() const { return bool(m_layout); }

        void key(uint32_t code, bool down);
        void text(const QString& text);
        // Nothing stays pressed (a device that leaves in the middle of a shortcut).
        void releaseAll();

        // As many characters as the second keyboard holds, on keys that are letters or digits everywhere: some apps read the key, not the
        // character, and one of these moves nothing.
        static constexpr int kSpare = 46;
        static constexpr int kMaxText = 4096; // characters in one go

      private:
        struct Place {
            uint32_t code;
            uint32_t mods;
            uint32_t group;
        };
        std::optional<Place> find(char32_t c, bool anyLevel) const;
        void                 tap(Board board, uint32_t code);
        void                 set(Board board, uint32_t depressed, uint32_t group);
        void                 shortcut(char32_t c);
        void                 type(char32_t c);
        void                 prepare(const QList<char32_t>& characters); // those the layout lacks get a key
        bool                 take(xkb_keymap* keymap);
        uint32_t             heldMods() const;
        bool                 inShortcut() const;

        struct Free {
            void operator()(xkb_context* p) const;
            void operator()(xkb_keymap* p) const;
            void operator()(xkb_state* p) const;
        };
        struct Now {
            uint32_t mods  = 0;
            uint32_t group = 0;
        };

        KeySink&                           m_sink;
        std::unique_ptr<xkb_context, Free> m_context;
        std::unique_ptr<xkb_keymap, Free>  m_layout;
        QByteArray                         m_text; // the layout, as libxkbcommon writes it
        QSet<uint32_t>                     m_held; // the real keys down now
        QList<char32_t>                    m_spare;
        Now                                m_now[2];
    };

} // namespace gf::connect
