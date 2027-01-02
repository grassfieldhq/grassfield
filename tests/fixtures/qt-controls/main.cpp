// The controls of the Qt widget style (ADR-0129) in an ordinary Qt Widgets application, for tests/integration/qt_controls.sh: every page is a window
// that grabs itself to DIR/PAGE.png and DIR/PAGE.ppm, and says where each named control is, in the window's own pixels (the scale is the picture's).
//   qt-controls DIR [--rtl] [--french] [--inactive] [--stay] [PAGE...]
// Lines: STYLE <name>, PAGE <page> <scale>, AT <page> <name> <x> <y> <w> <h> (a row of a tree is NAME:ROW), HINT <page> <name> <w> <h>,
// PART <page> <name> <x> <y> <w> <h> (the knob of a slider or the thumb of a scroll bar, where it answers the pointer), WRAP <page> <name> <row>
// <height its lines need> <height they have>, DONE. With --stay the windows stay, and lines on the standard input are actions: "grab NAME" does it
// all again for pages named PAGE-NAME and says GRABBED NAME; "screen NAME" takes what is on the screen, with nothing painted for it, as the page
// screen-NAME, and says the same; "tab CONTROL" and "click CONTROL" give a control the focus as the key and the mouse do; "key KEYS", "press KEY" and
// "release KEY" are keys as the window system sends them; "quit" ends.
// The page "accents" is made of the lines of the file QT_CONTROLS_PALETTES names (NAME and five colours: window, text, selection, its text, accent).
#include <QtCore/QFile>
#include <QtCore/QSocketNotifier>
#include <QtCore/QTimer>
#include <QtGui/QFocusEvent>
#include <QtGui/QPainter>
#include <QtGui/QScreen>
#include <QtGui/QStandardItemModel>
#include <QtGui/QTextLayout>
#include <QtTest/QTest>
#include <QtWidgets/QtWidgets>

#include <cstdio>

#include <fcntl.h>
#include <unistd.h>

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

// Nine accents in two appearances, as a KDE colour scheme gives them: the accent is the colour of the selection.
void accents()
{
    QFile file(qEnvironmentVariable("QT_CONTROLS_PALETTES"));
    if (!file.open(QIODevice::ReadOnly))
        return;
    QWidget *w = page("accents", QStringLiteral("Accents"));
    auto *column = new QVBoxLayout(w);
    while (!file.atEnd()) {
        const QStringList words = QString::fromUtf8(file.readLine()).split(QLatin1Char(' '), Qt::SkipEmptyParts);
        if (words.size() < 6)
            break;
        const auto colour = [&](int i) { return QColor(words.at(i).trimmed()); };
        QPalette p;
        for (const auto &[role, i] : {std::pair(QPalette::Window, 1), std::pair(QPalette::Base, 1), std::pair(QPalette::WindowText, 2), std::pair(QPalette::Text, 2),
                                      std::pair(QPalette::ButtonText, 2), std::pair(QPalette::Highlight, 3), std::pair(QPalette::HighlightedText, 4), std::pair(QPalette::Accent, 5)})
            p.setColor(role, colour(i));
        auto *bar = new QProgressBar;
        bar->setObjectName(words.at(0));
        bar->setPalette(p);
        bar->setAutoFillBackground(true);
        bar->setTextVisible(false);
        bar->setValue(50);
        bar->setFixedSize(200, 16);
        column->addWidget(bar);
    }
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

// Names that end on each side of where a row does, in rows as high as the view says their lines need.
void rows()
{
    QWidget *w = page("rows", QStringLiteral("Rows"));
    auto *row = new QHBoxLayout(w);
    QStringList names;
    for (int i = 1; i <= 30; ++i)
        names << QStringLiteral("Lorem ipsum dolor ") + QString(i, QLatin1Char('i'));
    auto *list = named(new QListWidget, "wrapped-list");
    list->setWordWrap(true);
    list->setFixedSize(190, 1040);
    list->addItems(names);
    row->addWidget(list);
    auto *table = named(new QTableWidget(int(names.size()), 1), "wrapped-table");
    for (int i = 0; i < names.size(); ++i)
        table->setItem(i, 0, new QTableWidgetItem(names.at(i)));
    table->setFixedSize(260, 1040);
    table->setColumnWidth(0, 180);
    table->resizeRowsToContents();
    row->addWidget(table);
}

// A control an application paints itself, and shows the keyboard on as Qt's documentation says.
class OwnButton : public QAbstractButton {
public:
    explicit OwnButton(const char *name)
    {
        setObjectName(QLatin1String(name));
        setText(QLatin1String(name));
    }
    QSize sizeHint() const override { return {110, 28}; }

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        p.drawText(rect(), int(Qt::AlignCenter), text());
        if (hasFocus()) {
            QStyleOptionFocusRect o;
            o.initFrom(this);
            o.rect = rect();
            style()->drawPrimitive(QStyle::PE_FrameFocusRect, &o, &p, this);
        }
    }
};

// Where the ring is not the one of a control Qt knows in an ordinary window: a control of the application's, one in a panel that closes by itself, and
// the current row of a tree whose columns show it together.
void keys()
{
    QWidget *w = page("keys", QStringLiteral("Keys"));
    auto *column = new QVBoxLayout(w);
    column->setContentsMargins(20, 20, 20, 20);
    column->setSpacing(16);
    auto *opener = named(new QPushButton(tr("Open", "Ouvrir")), "opener");
    column->addWidget(opener, 0, Qt::AlignLeft);
    column->addWidget(new OwnButton("own"), 0, Qt::AlignLeft);
    auto *tree = named(new QTreeWidget, "columns");
    tree->setHeaderLabels({tr("Name", "Nom"), tr("Size", "Taille")});
    tree->setRootIsDecorated(false);
    tree->setAllColumnsShowFocus(true);
    tree->setSelectionMode(QAbstractItemView::ExtendedSelection);
    for (const char *name : {"a", "b", "c", "d"})
        new QTreeWidgetItem(tree, {QLatin1String(name), QStringLiteral("1")});
    tree->setCurrentItem(tree->topLevelItem(0));
    tree->setFixedSize(300, 160);
    column->addWidget(tree);

    auto *panel = named(new QWidget(w, Qt::Popup), "panel");
    auto *inside = new QVBoxLayout(panel);
    inside->setContentsMargins(20, 20, 20, 20);
    inside->setSpacing(16);
    inside->addWidget(named(new QPushButton(tr("Apply", "Appliquer")), "panel-push"), 0, Qt::AlignLeft);
    inside->addWidget(named(new QCheckBox(tr("All", "Tout")), "panel-check"), 0, Qt::AlignLeft);
    auto *combo = named(new QComboBox, "panel-combo");
    combo->addItems({tr("Small", "Petit"), tr("Large", "Grand")});
    inside->addWidget(combo, 0, Qt::AlignLeft);
    inside->addWidget(new OwnButton("panel-own"), 0, Qt::AlignLeft);
    windows.append(panel);
    QObject::connect(opener, &QPushButton::clicked, panel, [=] {
        panel->move(w->mapToGlobal(QPoint(20, 60)));
        panel->show();
        panel->setFocus(Qt::PopupFocusReason);
    });
}

// A field with less room beside it than the ring takes, as at the edge of a KDE settings window.
void edge()
{
    QWidget *w = page("edge", QStringLiteral("Edge"));
    auto *edit = named(new QLineEdit(w), "edit-edge");
    edit->setGeometry(3, 3, 150, 22);
    w->setFixedSize(200, 60);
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
    QMenu *file = named(w->menuBar()->addMenu(tr("&File", "&Fichier")), "file");
    w->menuBar()->addMenu(tr("&Edit", "&Édition"))->addAction(tr("Undo", "Annuler"));
    w->menuBar()->addMenu(tr("&View", "&Affichage"))->addAction(tr("Zoom", "Zoom"));
    named(w->menuBar(), "menubar");
    file->addAction(tr("&Open…", "&Ouvrir…"))->setShortcut(QKeySequence::Open);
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

bool isPopup(const QWidget *w)
{
    return w->windowType() == Qt::Popup;
}

struct Slider : QSlider {
    using QSlider::initStyleOption;
};
struct ScrollBar : QScrollBar {
    using QScrollBar::initStyleOption;
};

// What only the style or the view knows about a control.
void sayInside(const char *page, const QWidget *root, QWidget *w)
{
    const QByteArray name = w->objectName().toUtf8();
    const auto part = [&](const auto *control, QStyle::ComplexControl complex, QStyle::SubControl handle) {
        QStyleOptionSlider o;
        control->initStyleOption(&o);
        const QRect r = w->style()->subControlRect(complex, &o, handle, w);
        std::printf("PART %s %s %d %d %d %d\n", page, name.constData(), r.x(), r.y(), r.width(), r.height());
    };
    if (qobject_cast<QSlider *>(w) != nullptr)
        part(static_cast<Slider *>(w), QStyle::CC_Slider, QStyle::SC_SliderHandle);
    else if (qobject_cast<QScrollBar *>(w) != nullptr)
        part(static_cast<ScrollBar *>(w), QStyle::CC_ScrollBar, QStyle::SC_ScrollBarSlider);
    else if (const auto *tree = qobject_cast<QTreeWidget *>(w); tree != nullptr && name == "columns") {
        for (int i = 0; i < tree->topLevelItemCount(); ++i) {
            const QRect r = tree->visualItemRect(tree->topLevelItem(i));
            const QPoint at = tree->viewport()->mapTo(root, r.topLeft());
            std::printf("AT %s columns:%d %d %d %d %d\n", page, i, at.x(), at.y(), r.width(), r.height());
        }
    } else if (auto *view = qobject_cast<QAbstractItemView *>(w); view != nullptr && name.startsWith("wrapped")) {
        for (int i = 0; i < view->model()->rowCount(); ++i) {
            const QModelIndex index = view->model()->index(i, 0);
            QStyleOptionViewItem o;
            o.initFrom(view);
            o.rect = view->visualRect(index);
            o.rect.setWidth(qMin(o.rect.width(), view->viewport()->width()));
            o.features = QStyleOptionViewItem::HasDisplay | QStyleOptionViewItem::WrapText;
            o.text = index.data().toString();
            o.font = view->font();
            const QRect room = view->style()->subElementRect(QStyle::SE_ItemViewItemText, &o, view);
            const int margin = view->style()->pixelMetric(QStyle::PM_FocusFrameHMargin, &o, view) + 1;
            QTextLayout lines(o.text, o.font);
            lines.beginLayout();
            qreal height = 0;
            for (QTextLine line = lines.createLine(); line.isValid(); line = lines.createLine()) {
                line.setLineWidth(room.width() - 2 * margin);
                height += line.height();
            }
            lines.endLayout();
            std::printf("WRAP %s %s %d %g %d\n", page, name.constData(), i, height, room.height());
        }
    }
}

// Each window is the active one for its picture, without a window manager to ask.
void activate(QWidget *w)
{
    QT_WARNING_PUSH
    QT_WARNING_DISABLE_DEPRECATED
    if (!isPopup(w))
        QApplication::setActiveWindow(inactive ? nullptr : w);
    QT_WARNING_POP
}

void grabWindows(const QString &suffix)
{
    for (QWidget *w : std::as_const(windows)) {
        if (!w->isVisible())
            continue;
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
        for (QWidget *c : inside) {
            if (!c->objectName().isEmpty() && !c->objectName().startsWith(QLatin1String("qt_")) && c->isVisibleTo(w) && c->window() == w) {
                say(name.constData(), w, c);
                sayInside(name.constData(), w, c);
                const QSize hint = c->sizeHint();
                std::printf("HINT %s %s %d %d\n", name.constData(), qPrintable(c->objectName()), hint.width(), hint.height());
            }
        }
    }
    std::fflush(stdout);
}

// What is on the screen now: a control that was not painted again is as it was.
void grabScreen(const QString &suffix)
{
    const QPixmap shot = QGuiApplication::primaryScreen()->grabWindow(0);
    const QByteArray name = "screen-" + suffix.toUtf8();
    for (const char *kind : {".png", ".ppm"})
        shot.save(outDir + QLatin1Char('/') + QString::fromUtf8(name) + QLatin1String(kind));
    std::printf("PAGE %s %g\n", name.constData(), shot.devicePixelRatio());
    const QList<QWidget *> all = QApplication::allWidgets();
    for (const QWidget *w : all) {
        if (!w->isVisible() || w->objectName().isEmpty() || w->objectName().startsWith(QLatin1String("qt_")))
            continue;
        const QPoint at = w->mapToGlobal(QPoint());
        std::printf("AT %s %s %d %d %d %d\n", name.constData(), qPrintable(w->objectName()), at.x(), at.y(), w->width(), w->height());
    }
}

// A key as the window system sends it: to the window, and from there to the menu or the control that has the keyboard.
void key(const QString &action, const QString &name)
{
    QWindow *window = windows.first()->windowHandle();
    const bool alt = name == QLatin1String("Alt");
    const QKeyCombination keys = alt ? QKeyCombination(Qt::Key_Alt) : QKeySequence(name)[0];
    if (action != QLatin1String("release"))
        QTest::sendKeyEvent(QTest::Press, window, keys.key(), QString(), keys.keyboardModifiers());
    // (Released as the key alone: another that is held stays so.)
    if (action != QLatin1String("press"))
        QTest::sendKeyEvent(QTest::Release, window, keys.key(), QString(), Qt::NoModifier);
}

void act(const QString &words)
{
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
    const QString action = words.section(QLatin1Char(' '), 0, 0), name = words.section(QLatin1Char(' '), 1);
    if (action == QLatin1String("key") || action == QLatin1String("press") || action == QLatin1String("release"))
        key(action, name);
    if (action == QLatin1String("grab") || action == QLatin1String("screen")) {
        if (action == QLatin1String("grab"))
            grabWindows(QLatin1Char('-') + name);
        else
            grabScreen(name);
        std::printf("GRABBED %s\n", qPrintable(name));
        std::fflush(stdout);
    }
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
    if (on("rows"))
        rows();
    if (on("edge"))
        edge();
    if (on("accents"))
        accents();
    if (on("keys"))
        keys();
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
        } else if (!isPopup(w)) {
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
    // A line at a time, each after what the one before did, as keys come: a wake-up may bring several, or come while a key is being handled.
    QByteArray pending;
    bool busy = false;
    QTimer next;
    next.setSingleShot(true);
    QObject::connect(&next, &QTimer::timeout, &app, [&] {
        const qsizetype end = pending.indexOf('\n');
        if (busy || end < 0)
            return;
        const QString line = QString::fromUtf8(pending.left(end));
        pending.remove(0, end + 1);
        if (line == QLatin1String("quit"))
            return app.quit();
        busy = true;
        act(line);
        busy = false;
        next.start(20);
    });
    QSocketNotifier input(fileno(stdin), QSocketNotifier::Read);
    if (stay) {
        fcntl(fileno(stdin), F_SETFL, O_NONBLOCK);
        QObject::connect(&input, &QSocketNotifier::activated, &app, [&] {
            char bytes[256];
            for (ssize_t got = read(fileno(stdin), bytes, sizeof bytes); got > 0; got = read(fileno(stdin), bytes, sizeof bytes))
                pending.append(bytes, got);
            if (!next.isActive())
                next.start(0);
        });
    } else {
        input.setEnabled(false);
    }
    return app.exec();
}
