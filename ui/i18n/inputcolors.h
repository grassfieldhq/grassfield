// The colours of the text an input method holds back (the "^" that waits for its letter, a Compose sequence), shared by the shell's plugin
// and the apps. fcitx5's Qt plugin paints that text with the highlight of the application's palette, which came from the platform
// theme: a bright blue square in Grassfield's fields (audit A12-04). The palette takes the colours the fields give a selection
// (Grassfield.Ui's Appearance.highlight and highlightText), read when a field takes the focus, so that they follow the appearance.
#pragma once

#include "inputsecrets.h"

#include <QColor>
#include <QGuiApplication>
#include <QObject>
#include <QPalette>
#include <QQmlEngine>
#include <QVariant>

namespace GrassfieldInput
{
inline void followColors(QQmlEngine *engine)
{
    if (!engine || !qGuiApp)
        return;
    QObject::connect(qGuiApp, &QGuiApplication::focusObjectChanged, engine, [engine](QObject *focused) {
        // Only what holds such text back: an open field, and no password's, which holds back a dot. The lock, whose only field is one,
        // never follows the appearance (tests/security/lock_palette_render.sh).
        if (!focused || SecretFields::holdsSecret(focused))
            return;
        QInputMethodQueryEvent open(Qt::ImEnabled);
        QCoreApplication::sendEvent(focused, &open);
        if (!open.value(Qt::ImEnabled).toBool())
            return;
        const QObject *appearance = engine->singletonInstance<QObject *>("Grassfield.Ui", "Appearance");
        if (!appearance)
            return;
        const QColor back = appearance->property("highlight").value<QColor>();
        const QColor text = appearance->property("highlightText").value<QColor>();
        const QPalette now = QGuiApplication::palette();
        if (!back.isValid() || !text.isValid() || (now.color(QPalette::Active, QPalette::Highlight) == back && now.color(QPalette::Active, QPalette::HighlightedText) == text))
            return;
        // Only these two roles: the others stay the platform theme's.
        QPalette palette;
        palette.setColor(QPalette::Highlight, back);
        palette.setColor(QPalette::HighlightedText, text);
        QGuiApplication::setPalette(palette);
    });
}
} // namespace GrassfieldInput
