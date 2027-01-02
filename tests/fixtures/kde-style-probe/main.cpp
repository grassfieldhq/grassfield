// tests/integration/qt_controls.sh: the widget style a KDE application has once KDE's own code chose one, as KWrite, Dolphin or KCalc do at their
// start (KStyleManager::initStyle, ADR-0129). Prints BEFORE and AFTER with the style's name; --set NAME is an application that names one itself. Then three
// things KDE leaves to the style: PAGES, the weight of the names in the list of a settings window (KPageView), SIDE, how far that list, as wide as KDE
// makes it for its names, still scrolls from side to side, and THIN, the width Dolphin takes the
// margins of its status text from (a splitter's, asked for a widget that is none).
#include <KPageWidget>
#include <KStyleManager>

#include <QtWidgets/QAbstractItemView>
#include <QtWidgets/QApplication>
#include <QtWidgets/QScrollBar>
#include <QtWidgets/QStyle>

#include <cstdio>

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    std::printf("BEFORE %s\n", qPrintable(QApplication::style()->name()));
    KStyleManager::initStyle();
    const QStringList words = app.arguments();
    if (const qsizetype at = words.indexOf(QStringLiteral("--set")); at > 0 && at + 1 < words.size())
        QApplication::setStyle(words.at(at + 1));
    std::printf("AFTER %s\n", qPrintable(QApplication::style()->name()));
    KPageWidget pages;
    pages.setFaceType(KPageView::List);
    for (int i = 0; i < 20; ++i)
        pages.addPage(new QWidget, QStringLiteral("A page of settings"));
    pages.resize(600, 300);
    pages.setAttribute(Qt::WA_DontShowOnScreen);
    pages.show();
    QApplication::processEvents();
    for (const QAbstractItemView *view : pages.findChildren<QAbstractItemView *>()) {
        if (view->inherits("KDEPrivate::KPageListView"))
            std::printf("PAGES %s\nSIDE %d\n", view->font().bold() ? "bold" : "regular", view->horizontalScrollBar()->maximum());
    }
    QWidget status;
    std::printf("THIN %d\n", QApplication::style()->pixelMetric(QStyle::PM_SplitterWidth, nullptr, &status));
    return 0;
}
