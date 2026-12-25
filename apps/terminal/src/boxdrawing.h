// Characters drawn on the cell's own pixels instead of taken from a font (docs/specs/terminal.md TM7): borders, blocks, Braille
// and the shapes of prompt themes only look right when they meet their neighbours exactly, at every size and scale.
#pragma once

#include <QImage>

namespace terminal {

// U+2500..259F (lines and blocks), U+2800..28FF (Braille), U+E0B0..E0BF (wedges and rounds), U+1FB00..1FB3B (sextants) and
// U+1FB70..1FB8B (eighths).
bool isDrawn(char32_t character);

// The character as a mask (Format_ARGB32_Premultiplied, white where it is inked) of one cell. `line` is the thickness of a light line in
// pixels.
QImage drawnCharacter(char32_t character, int width, int height, int line);

// Underlines that a rectangle cannot draw: one cell of a curl, of dots or of dashes, `line` thick, that joins the next one.
enum class Underline { Curly, Dotted, Dashed };
QImage drawnUnderline(Underline style, int width, int line);

} // namespace terminal
