// tests/shell/qt_text_size.sh: a Qt Widgets application whose theme is the plugin given in argv[1]. Prints the sizes of its fonts and
// the height of a button at the start, then again after each change of the application's font.
#include <QtWidgets>
#include <private/qguiapplication_p.h>
#include <qpa/qplatformtheme.h>
#include <qpa/qplatformthemeplugin.h>
#include <qpa/qwindowsysteminterface.h>

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    QPluginLoader loader(QString::fromLocal8Bit(argv[1]));
    auto *plugin = qobject_cast<QPlatformThemePlugin *>(loader.instance());
    if (!plugin) {
        fprintf(stderr, "%s\n", qPrintable(loader.errorString()));
        return 1;
    }
    QGuiApplicationPrivate::platform_theme = plugin->create(QStringLiteral("grassfield"), {});
    QWindowSystemInterface::handleThemeChange<QWindowSystemInterface::SynchronousDelivery>();
    QWidget window;
    auto *box = new QVBoxLayout(&window);
    QLabel label(QStringLiteral("text"));
    QPushButton button(QStringLiteral("button"));
    box->addWidget(&label);
    box->addWidget(&button);
    window.show();
    const auto say = [&](const char *when) {
        printf("%s app=%.2f label=%.2f button=%.2f menu=%.2f height=%d\n", when, QApplication::font().pointSizeF(), label.font().pointSizeF(),
               button.font().pointSizeF(), QApplication::font("QMenu").pointSizeF(), button.sizeHint().height());
        fflush(stdout);
    };
    say("start");
    // The portal's change comes one second after the first line is read; a change that never comes ends the probe.
    QTimer poll;
    double before = label.font().pointSizeF();
    QObject::connect(&poll, &QTimer::timeout, &app, [&] {
        if (label.font().pointSizeF() == before)
            return;
        before = label.font().pointSizeF();
        say("after");
        app.quit();
    });
    poll.start(50);
    QTimer::singleShot(QByteArray(argv[2]).toInt(), &app, [&] { say("end"); app.quit(); });
    return app.exec();
}
