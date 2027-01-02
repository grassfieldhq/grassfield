// The picture of a drag under the pointer where it was taken, shared by the shell's plugin and the apps that start drags.
// Qt paints the picture as soon as its window opens, then starts the drag, then keeps where the picture goes for the next time it paints
// it (QWaylandDrag::startDrag). On a display at 100 % there is no next time: the picture hung from the pointer by its corner (audit of file
// drags, 2027-01-02). Painted once more when the drag runs, it takes its place (the plugin's DragIcon.cpp keeps it there).
#pragma once

#include <QCoreApplication>
#include <QEvent>
#include <QObject>
#include <QPaintDeviceWindow>
#include <QTimer>
#include <QVariant>

namespace GrassfieldDrag
{
class PictureAgain : public QObject
{
public:
    using QObject::QObject;

    bool eventFilter(QObject *object, QEvent *event) override
    {
        // Qt's own window for that picture, a private class: known by its name, and left as it is by a Qt that names it otherwise.
        if (event->type() != QEvent::Expose || !object->inherits("QShapedPixmapWindow") || object->property(again).toBool())
            return false;
        auto *picture = qobject_cast<QPaintDeviceWindow *>(object);
        if (!picture || !picture->isExposed())
            return false;
        object->setProperty(again, true);
        // After this turn of the event loop: the drag is under way then.
        QTimer::singleShot(0, picture, [picture] { picture->update(); });
        return false;
    }

private:
    static constexpr const char *again = "_grassfieldPaintedAgain";
};

// Once per process, before the first drag: the shell's plugin and every main() whose windows start one.
inline void keepPicture()
{
    static bool kept = false;
    QCoreApplication *app = QCoreApplication::instance();
    if (kept || !app)
        return;
    kept = true;
    app->installEventFilter(new PictureAgain(app));
}
} // namespace GrassfieldDrag
