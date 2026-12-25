// Search's Paste As › (ADR-0079 section 3.3, docs/specs/clipboard.md CB-16): what a text item becomes in another form. Pure
// functions of the item, run in the helper because the full text never leaves it (ADR-0034 §2): no HTML engine, no network, no
// file. Each is one pass over its input, and what it writes is bounded by kFormCap, so an item made to blow up (nesting,
// repeated links) is refused instead of filling the memory.
#pragma once

#include "cliplogic.h"

namespace ClipLogic
{
// What a form may write at most (UTF-16 units): indentation and link targets repeat, an item's own text never comes near it.
constexpr qsizetype kFormCap = 4 * 1024 * 1024;
// Deeper JSON than this is refused (a stack, not a recursion: the limit bounds the indentation).
constexpr int kJsonDepth = 256;
// Quotes and list items inside one another past this many add no more indentation to the Markdown.
constexpr int kMarkdownDepth = 16;

enum class Form { OneLine, UpperCase, LowerCase, Markdown, Json };
// The form's name in the line protocol (`C <id> <form>`): one-line, upper, lower, markdown, json.
bool formFromName(const QByteArray &name, Form *form);

enum class FormResult {
    Ok,
    Unavailable, // not a text item, no HTML part for Markdown, nothing left, or past kFormCap
    NotJson, // the text is not one JSON value (RFC 8259)
};
FormResult toForm(const Item &item, Form form, QString *out);

// The forms, exposed for tests.
QString oneLine(const QString &text);
FormResult indentJson(const QString &text, QString *out);
FormResult htmlToMarkdown(const QByteArray &html, QString *out);
} // namespace ClipLogic
