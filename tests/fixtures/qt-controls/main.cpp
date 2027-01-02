// The controls of the Qt widget style (ADR-0129) in an ordinary Qt Widgets application, for tests/integration/qt_controls.sh: every page is a window
// that grabs itself to DIR/PAGE.png and DIR/PAGE.ppm, and says where each named control is, in the window's own pixels (the scale is the picture's).
//   qt-controls DIR [--rtl] [--french] [--inactive] [--stay] [PAGE...]
// Lines: STYLE <name>, PAGE <page> <scale>, AT <page> <name> <x> <y> <w> <h>, HINT <page> <name> <w> <h>, DONE. With --stay the windows stay, and lines
// on the standard input are actions: "grab NAME" does it all again for pages named PAGE-NAME and says GRABBED NAME, "tab CONTROL" and "click CONTROL"
// give a control the focus as the key and the mouse do, "quit" ends.
#include <QtCore/QFile>
#include <QtCore/QSocketNotifier>
#include <QtCore/QTimer>
#include <QtGui/QFocusEvent>
#include <QtGui/QPainter>
#include <QtGui/QStandardItemModel>
#include <QtWidgets/QtWidgets>

#include <cstdio>
#include <iostream>

namespace {

bool french = false;
bool inactive = false;
QString outDir;
QList<QWidget *> windows;

QString tr(const char *english, const char *local)
{
    return french ? QString::fromUtf8(local) : QString::fromUtf8(english);
}

template <typename W> W *named(W *w, const char *name)
{
    w->setObjectName(QLatin1String(name));
    return w;
}

// The pointer on a control, or its button held, as a picture shows it: no pointer moves.
template <typename W> W *hovered(W *w)
{
    w->setAttribute(Qt::WA_UnderMouse);
    return w;
}

QWidget *page(const char *name, const QString &title)
{
    auto *w = named(new QWidget, name);
    w->setWindowTitle(title);
    windows.append(w);
    return w;
}

void buttons()
{
    QWidget *w = page("buttons", QStringLiteral("Buttons"));
    auto *grid = new QGridLayout(w);
    grid->setContentsMargins(20, 20, 20, 20);
    grid->setHorizontalSpacing(16);
    grid->setVerticalSpacing(14);
    const QIcon icon = w->style()->standardIcon(QStyle::SP_FileIcon);
    int row = 0;
    const auto line = [&](const QList<QWidget *> &all) {
        int column = 0;
        for (QWidget *one : all)
            grid->addWidget(one, row, column++, Qt::AlignLeft | Qt::AlignVCenter);
        ++row;
    };
    auto *plain = named(new QPushButton(tr("Cancel", "Annuler")), "push");
    auto *primary = named(new QPushButton(tr("&Save", "&Enregistrer")), "push-default");
    primary->setDefault(true);
    auto *over = hovered(named(new QPushButton(tr("Hover", "Survol")), "push-hover"));
    auto *down = named(new QPushButton(tr("Pressed", "Enfoncé")), "push-down");
    down->setDown(true);
    auto *off = named(new QPushButton(tr("Disabled", "Désactivé")), "push-off");
    off->setEnabled(false);
    line({plain, primary, over, down, off});

    auto *flat = named(new QPushButton(tr("Flat", "À plat")), "push-flat");
    flat->setFlat(true);
    auto *on = named(new QPushButton(tr("On", "Activé")), "push-on");
    on->setCheckable(true);
    on->setChecked(true);
    auto *menu = named(new QPushButton(tr("Options", "Options")), "push-menu");
    menu->setMenu(new QMenu(menu));
    auto *withIcon = named(new QPushButton(icon, tr("Open…", "Ouvrir…")), "push-icon");
    auto *offPrimary = named(new QPushButton(tr("&Replace all", "Tout &remplacer")), "push-long");
    line({flat, on, menu, withIcon, offPrimary});

    const auto tool = [&](const char *name, bool raise) {
        auto *t = named(new QToolButton, name);
        t->setIcon(icon);
        t->setAutoRaise(raise);
        return t;
    };
    auto *toolPlain = tool("tool", true);
    auto *toolOver = hovered(tool("tool-hover", true));
    auto *toolOn = tool("tool-on", true);
    toolOn->setCheckable(true);
    toolOn->setChecked(true);
    auto *toolSplit = tool("tool-split", false);
    toolSplit->setMenu(new QMenu(toolSplit));
    toolSplit->setPopupMode(QToolButton::MenuButtonPopup);
    auto *toolMenu = tool("tool-menu", true);
    toolMenu->setText(tr("View", "Présentation"));
    toolMenu->setToolButtonStyle(Qt::ToolButtonTextBesideIcon);
    toolMenu->setMenu(new QMenu(toolMenu));
    toolMenu->setPopupMode(QToolButton::InstantPopup);
    line({toolPlain, toolOver, toolOn, toolSplit, toolMenu});
    auto *toolRaised = tool("tool-raised", false);
    auto *toolRaisedOn = tool("tool-raised-on", false);
    toolRaisedOn->setCheckable(true);
    toolRaisedOn->setChecked(true);
    auto *toolText = named(new QToolButton, "tool-text");
    toolText->setText(QStringLiteral("…"));
    auto *arrow = named(new QToolButton, "tool-arrow");
    arrow->setArrowType(Qt::DownArrow);
    line({toolRaised, toolRaisedOn, toolText, arrow});

    const auto box = [&](const char *name, const QString &text, Qt::CheckState state, bool enabled = true) {
        auto *c = named(new QCheckBox(text), name);
        c->setTristate(state == Qt::PartiallyChecked);
        c->setCheckState(state);
        c->setEnabled(enabled);
        return c;
    };
    line({box("check-off", tr("Off", "Non"), Qt::Unchecked), box("check-on", tr("On", "Oui"), Qt::Checked), box("check-some", tr("Some", "En partie"), Qt::PartiallyChecked),
          box("check-dim", tr("Disabled", "Désactivée"), Qt::Checked, false), hovered(box("check-hover", tr("Hover", "Survol"), Qt::Unchecked))});
    const auto radio = [&](const char *name, const QString &text, bool on, bool enabled = true) {
        auto *r = named(new QRadioButton(text), name);
        r->setAutoExclusive(false);
        r->setChecked(on);
        r->setEnabled(enabled);
        return r;
    };
    line({radio("radio-off", tr("Off", "Non"), false), radio("radio-on", tr("On", "Oui"), true), radio("radio-dim", tr("Disabled", "Désactivé"), true, false)});
}

void fields()
{
    QWidget *w = page("fields", QStringLiteral("Fields"));
    auto *form = new QFormLayout(w);
    form->setContentsMargins(20, 20, 20, 20);
    form->setVerticalSpacing(14);
    auto *edit = named(new QLineEdit(tr("My documents", "Mes documents")), "edit");
    edit->setClearButtonEnabled(true);
    form->addRow(tr("Name:", "Nom :"), edit);
    auto *empty = named(new QLineEdit, "edit-empty");
    empty->setPlaceholderText(tr("Search", "Rechercher"));
    form->addRow(tr("Empty:", "Vide :"), empty);
    auto *off = named(new QLineEdit(tr("Read only", "Lecture seule")), "edit-off");
    off->setEnabled(false);
    form->addRow(tr("Disabled:", "Désactivé :"), off);
    auto *spin = named(new QSpinBox, "spin");
    spin->setRange(0, 100);
    spin->setValue(42);
    form->addRow(tr("Copies:", "Copies :"), spin);
    auto *real = named(new QDoubleSpinBox, "spin-least");
    real->setSuffix(QStringLiteral(" cm"));
    form->addRow(tr("Margin:", "Marge :"), real);
    form->addRow(tr("Date:", "Date :"), named(new QDateTimeEdit(QDateTime(QDate(2027, 1, 2), QTime(9, 30))), "date"));
    auto *combo = named(new QComboBox, "combo");
    combo->addItems({tr("Automatic", "Automatique"), tr("Light", "Clair"), tr("Dark", "Sombre")});
    form->addRow(tr("Appearance:", "Apparence :"), combo);
    auto *typed = named(new QComboBox, "combo-edit");
    typed->setEditable(true);
    typed->addItems({QStringLiteral("100 %"), QStringLiteral("125 %")});
    form->addRow(tr("Zoom:", "Zoom :"), typed);
    auto *comboOff = named(new QComboBox, "combo-off");
    comboOff->addItem(tr("Nothing", "Rien"));
    comboOff->setEnabled(false);
    form->addRow(tr("Disabled:", "Désactivé :"), comboOff);
    auto *text = named(new QPlainTextEdit(tr("Several lines\nof text", "Plusieurs lignes\nde texte")), "text");
    text->setFixedHeight(64);
    form->addRow(tr("Notes:", "Notes :"), text);
}

void ranges()
{
    QWidget *w = page("ranges", QStringLiteral("Ranges"));
    auto *column = new QVBoxLayout(w);
    column->setContentsMargins(20, 20, 20, 20);
    column->setSpacing(16);
    const auto slider = [&](const char *name, int value, bool enabled = true) {
        auto *s = named(new QSlider(Qt::Horizontal), name);
        s->setRange(0, 100);
        s->setValue(value);
        s->setEnabled(enabled);
        s->setMinimumWidth(240);
        column->addWidget(s);
        return s;
    };
    slider("slider", 40);
    auto *ticks = slider("slider-ticks", 50);
    ticks->setTickPosition(QSlider::TicksBelow);
    ticks->setTickInterval(25);
    slider("slider-off", 60, false);
    const auto bar = [&](const char *name, int value, bool text) {
        auto *p = named(new QProgressBar, name);
        p->setValue(value);
        p->setTextVisible(text);
        column->addWidget(p);
        return p;
    };
    bar("progress", 40, false);
    bar("progress-text", 65, true);
    bar("progress-wait", 0, false)->setRange(0, 0);
    auto *row = new QHBoxLayout;
    auto *tall = named(new QSlider(Qt::Vertical), "slider-tall");
    tall->setValue(30);
    tall->setFixedHeight(100);
    row->addWidget(tall);
    auto *tallBar = named(new QProgressBar, "progress-tall");
    tallBar->setOrientation(Qt::Vertical);
    tallBar->setValue(50);
    tallBar->setFixedHeight(100);
    row->addWidget(tallBar);
    auto *dial = named(new QDial, "dial");
    dial->setRange(0, 100);
    dial->setValue(30);
    dial->setNotchesVisible(true);
    dial->setNotchTarget(20);
    dial->setFixedSize(80, 80);
    row->addWidget(dial);
    auto *scroll = named(new QScrollBar(Qt::Vertical), "scroll");
    scroll->setRange(0, 100);
    scroll->setPageStep(50);
    scroll->setValue(20);
    scroll->setFixedHeight(100);
    row->addWidget(scroll);
    auto *across = named(new QScrollBar(Qt::Horizontal), "scroll-across");
    across->setRange(0, 100);
    across->setPageStep(50);
    row->addWidget(across, 1);
    column->addLayout(row);
}

void views()
{
    QWidget *w = page("views", QStringLiteral("Views"));
    auto *grid = new QGridLayout(w);
    grid->setContentsMargins(20, 20, 20, 20);
    grid->setSpacing(14);
    auto *tree = named(new QTreeWidget, "tree");
    tree->setHeaderLabels({tr("Name", "Nom"), tr("Size", "Taille"), tr("Kind", "Type")});
    tree->setAlternatingRowColors(true);
    tree->setSortingEnabled(true);
    tree->sortByColumn(0, Qt::AscendingOrder);
    const QIcon folder = w->style()->standardIcon(QStyle::SP_DirIcon);
    auto *first = new QTreeWidgetItem(tree, {tr("Documents", "Documents"), QStringLiteral("—"), tr("Folder", "Dossier")});
    first->setIcon(0, folder);
    for (int i = 1; i < 4; ++i) {
        auto *child = new QTreeWidgetItem(first, {QStringLiteral("rapport-%1.odt").arg(i), QStringLiteral("%1 Ko").arg(12 * i), tr("Document", "Document")});
        child->setCheckState(0, i == 2 ? Qt::Checked : Qt::Unchecked);
        if (i == 2) {
            child->setSelected(true);
            tree->setCurrentItem(child);
        }
    }
    auto *second = new QTreeWidgetItem(tree, {tr("Pictures", "Images"), QStringLiteral("—"), tr("Folder", "Dossier")});
    second->setIcon(0, folder);
    new QTreeWidgetItem(second, {QStringLiteral("a")});
    first->setExpanded(true);
    tree->setMinimumSize(360, 170);
    grid->addWidget(tree, 0, 0, 1, 2);
    auto *list = named(new QListWidget, "list");
    for (const char *name : {"Fedora", "Arch Linux", "Debian", "openSUSE", "Alpine", "Gentoo", "Void", "NixOS"})
        list->addItem(QLatin1String(name));
    list->setCurrentRow(1);
    list->setFixedHeight(120);
    grid->addWidget(list, 1, 0);
    auto *table = named(new QTableWidget(3, 2), "table");
    table->setHorizontalHeaderLabels({tr("Left", "Gauche"), tr("Right", "Droite")});
    for (int r = 0; r < 3; ++r) {
        for (int c = 0; c < 2; ++c)
            table->setItem(r, c, new QTableWidgetItem(QString::number(r * 2 + c)));
    }
    table->setCurrentCell(1, 1);
    table->setFixedHeight(120);
    grid->addWidget(table, 1, 1);
}

void groups()
{
    QWidget *w = page("groups", QStringLiteral("Groups"));
    auto *column = new QVBoxLayout(w);
    column->setContentsMargins(20, 20, 20, 20);
    column->setSpacing(14);
    auto *tabs = named(new QTabWidget, "tabs");
    for (const QString &title : {tr("General", "Général"), tr("Appearance", "Apparence"), tr("Shortcuts", "Raccourcis"), tr("Advanced", "Avancé")}) {
        auto *inside = new QWidget;
        auto *v = new QVBoxLayout(inside);
        v->addWidget(new QLabel(title));
        v->addWidget(new QCheckBox(tr("Show the path", "Afficher le chemin")));
        tabs->addTab(inside, title);
    }
    tabs->setCurrentIndex(1);
    column->addWidget(tabs);
    auto *documents = named(new QTabBar, "tabs-documents");
    documents->setDocumentMode(true);
    documents->setTabsClosable(true);
    documents->setDrawBase(false);
    for (const char *name : {"main.cpp", "README.md", "notes.txt"})
        documents->addTab(QLatin1String(name));
    column->addWidget(documents, 0, Qt::AlignLeft);
    auto *row = new QHBoxLayout;
    auto *group = named(new QGroupBox(tr("Print range", "Étendue d’impression")), "group");
    auto *v = new QVBoxLayout(group);
    v->addWidget(new QRadioButton(tr("All pages", "Toutes les pages")));
    v->addWidget(new QRadioButton(tr("Selection", "Sélection")));
    row->addWidget(group);
    auto *check = named(new QGroupBox(tr("Header", "En-tête")), "group-check");
    check->setCheckable(true);
    auto *v2 = new QVBoxLayout(check);
    v2->addWidget(new QLineEdit(tr("Page 1", "Page 1")));
    v2->addWidget(new QCheckBox(tr("Date", "Date")));
    row->addWidget(check);
    column->addLayout(row);
    auto *rule = named(new QFrame, "rule");
    rule->setFrameStyle(int(QFrame::HLine) | int(QFrame::Sunken));
    column->addWidget(rule);
    auto *buttons = named(new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel | QDialogButtonBox::Apply), "dialog-buttons");
    column->addWidget(buttons);
}

void mainWindow()
{
    auto *w = named(new QMainWindow, "window");
    w->setWindowTitle(QStringLiteral("Window"));
    windows.append(w);
    w->menuBar()->setNativeMenuBar(false);
    QMenu *file = w->menuBar()->addMenu(tr("&File", "&Fichier"));
    w->menuBar()->addMenu(tr("&Edit", "&Édition"))->addAction(tr("Undo", "Annuler"));
    w->menuBar()->addMenu(tr("&View", "&Affichage"))->addAction(tr("Zoom", "Zoom"));
    named(w->menuBar(), "menubar");
    file->addAction(tr("Open…", "Ouvrir…"))->setShortcut(QKeySequence::Open);
    auto *bar = named(w->addToolBar(QStringLiteral("Main")), "toolbar");
    for (const QStyle::StandardPixmap symbol : {QStyle::SP_ArrowBack, QStyle::SP_ArrowForward, QStyle::SP_BrowserReload})
        bar->addAction(w->style()->standardIcon(symbol), QStringLiteral("x"));
    bar->addSeparator();
    QAction *pinned = bar->addAction(w->style()->standardIcon(QStyle::SP_FileDialogDetailedView), QStringLiteral("x"));
    pinned->setCheckable(true);
    pinned->setChecked(true);
    bar->addWidget(new QLineEdit(QStringLiteral("~/Documents")));
    auto *split = named(new QSplitter, "splitter");
    auto *places = named(new QListWidget, "places");
    places->addItems({tr("Home", "Dossier personnel"), tr("Documents", "Documents"), tr("Downloads", "Téléchargements")});
    places->setCurrentRow(1);
    split->addWidget(places);
    auto *text = named(new QTextEdit, "editor");
    text->setPlainText(tr("A view that fills its window has no box of its own.", "Une vue qui remplit sa fenêtre n’a pas de cadre à elle."));
    split->addWidget(text);
    split->setSizes({170, 300});
    w->setCentralWidget(split);
    auto *dock = named(new QDockWidget(tr("Outline", "Plan")), "dock");
    dock->setWidget(new QLabel(tr("Nothing to show", "Rien à afficher")));
    w->addDockWidget(Qt::RightDockWidgetArea, dock);
    w->statusBar()->showMessage(tr("3 items", "3 éléments"));
    named(w->statusBar(), "status");
    w->resize(700, 320);
}

QMenu *menu()
{
    auto *m = named(new QMenu, "menu");
    auto *open = m->addAction(tr("&Open…", "&Ouvrir…"));
    open->setShortcut(QKeySequence::Open);
    m->addMenu(tr("Open &Recent", "Ouvrir un document &récent"))->addAction(QStringLiteral("a"));
    m->addSection(tr("Show", "Afficher"));
    auto *bar = m->addAction(tr("Toolbar", "Barre d’outils"));
    bar->setCheckable(true);
    bar->setChecked(true);
    auto *side = m->addAction(tr("Sidebar", "Barre latérale"));
    side->setCheckable(true);
    m->addSeparator();
    auto *off = m->addAction(tr("Close", "Fermer"));
    off->setShortcut(QKeySequence::Close);
    off->setEnabled(false);
    auto *quit = m->addAction(tr("&Quit", "&Quitter"));
    quit->setShortcut(QKeySequence(Qt::CTRL | Qt::Key_Q));
    m->setActiveAction(bar);
    return m;
}

void say(const char *page, const QWidget *root, const QWidget *w)
{
    const QPoint at = w->mapTo(root, QPoint());
    std::printf("AT %s %s %d %d %d %d\n", page, qPrintable(w->objectName()), at.x(), at.y(), w->width(), w->height());
}

// Each window is the active one for its picture, without a window manager to ask.
void activate(QWidget *w)
{
    QT_WARNING_PUSH
    QT_WARNING_DISABLE_DEPRECATED
    if (qobject_cast<QMenu *>(w) == nullptr)
        QApplication::setActiveWindow(inactive ? nullptr : w);
    QT_WARNING_POP
}

void grabWindows(const QString &suffix)
{
    for (QWidget *w : std::as_const(windows)) {
        activate(w);
        // Above a colour that is in no theme, so that what a window leaves clear is seen.
        const QPixmap shot = w->grab();
        QPixmap seen(shot.size());
        seen.setDevicePixelRatio(shot.devicePixelRatio());
        seen.fill(QColor(255, 0, 255));
        QPainter(&seen).drawPixmap(0, 0, shot);
        const QByteArray name = (w->objectName() + suffix).toUtf8();
        for (const char *kind : {".png", ".ppm"})
            seen.save(outDir + QLatin1Char('/') + QString::fromUtf8(name) + QLatin1String(kind));
        std::printf("PAGE %s %g\n", name.constData(), shot.devicePixelRatio());
        say(name.constData(), w, w);
        const QList<QWidget *> inside = w->findChildren<QWidget *>();
        for (const QWidget *c : inside) {
            if (!c->objectName().isEmpty() && !c->objectName().startsWith(QLatin1String("qt_")) && c->isVisibleTo(w)) {
                say(name.constData(), w, c);
                const QSize hint = c->sizeHint();
                std::printf("HINT %s %s %d %d\n", name.constData(), qPrintable(c->objectName()), hint.width(), hint.height());
            }
        }
    }
    std::fflush(stdout);
}

} // namespace

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    QStringList wanted = app.arguments().mid(1);
    french = wanted.removeAll(QStringLiteral("--french")) > 0;
    const bool stay = wanted.removeAll(QStringLiteral("--stay")) > 0, rtl = wanted.removeAll(QStringLiteral("--rtl")) > 0;
    inactive = wanted.removeAll(QStringLiteral("--inactive")) > 0;
    if (rtl)
        QApplication::setLayoutDirection(Qt::RightToLeft);
    if (wanted.isEmpty())
        return 2;
    outDir = wanted.takeFirst();
    const auto on = [&](const char *name) { return wanted.isEmpty() || wanted.contains(QLatin1String(name)); };
    std::printf("STYLE %s\n", qPrintable(QApplication::style()->name()));
    if (on("buttons"))
        buttons();
    if (on("fields"))
        fields();
    if (on("ranges"))
        ranges();
    if (on("views"))
        views();
    if (on("groups"))
        groups();
    if (on("window"))
        mainWindow();
    if (on("menu")) {
        QMenu *m = menu();
        m->resize(m->sizeHint());
        windows.append(m);
    }
    for (QWidget *w : std::as_const(windows)) {
        if (qobject_cast<QMenu *>(w) != nullptr) {
            w->setAttribute(Qt::WA_DontShowOnScreen);
            static_cast<QMenu *>(w)->popup(QPoint(0, 0));
        } else {
            w->show();
        }
    }
    QTimer::singleShot(400, &app, [&] {
        grabWindows({});
        std::printf("DONE\n");
        std::fflush(stdout);
        if (!stay)
            app.quit();
    });
    QSocketNotifier input(fileno(stdin), QSocketNotifier::Read);
    if (stay) {
        QObject::connect(&input, &QSocketNotifier::activated, &app, [&] {
            std::string line;
            if (!std::getline(std::cin, line) || line == "quit") {
                app.quit();
                return;
            }
            const QString words = QString::fromStdString(line);
            for (const auto &[action, reason] : {std::pair{"tab ", Qt::TabFocusReason}, std::pair{"click ", Qt::MouseFocusReason}}) {
                if (!words.startsWith(QLatin1String(action)))
                    continue;
                const QString name = words.mid(words.indexOf(QLatin1Char(' ')) + 1);
                for (QWidget *w : std::as_const(windows)) {
                    if (auto *control = w->findChild<QWidget *>(name)) {
                        activate(w);
                        control->setFocus(reason);
                    }
                }
            }
            if (words.startsWith(QLatin1String("grab "))) {
                grabWindows(QLatin1Char('-') + words.mid(5));
                std::printf("GRABBED %s\n", qPrintable(words.mid(5)));
                std::fflush(stdout);
            }
        });
    } else {
        input.setEnabled(false);
    }
    return app.exec();
}
