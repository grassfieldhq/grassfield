#include "terminalview.h"

#include "links.h"
#include "terminalaccessible.h"

#include <QClipboard>
#include <QCursor>
#include <QGuiApplication>
#include <QQuickWindow>
#include <QSGClipNode>
#include <QSGGeometry>
#include <QSGRectangleNode>
#include <QStyleHints>
#include <chrono>
#include <cmath>

namespace terminal {

namespace {

constexpr int kWheelLines = 3;     // a notch of the wheel
constexpr int kBlinkForMs = 10000; // after the last key the cursor stays: a pane at rest draws nothing
constexpr int kSettleAfterMs = 120;
constexpr int kDragScrollMs = 15;
constexpr int kSpeechMs = 100;
constexpr int kAnimationMs = 8; // the shortest wait between two frames of an image
constexpr int kImagesMax = 1024; // places of images drawn in one frame: a program can ask for any number
constexpr int kLinkRows = 32;   // rows that an address may wrap over, above and below the pointer

class ClipNode : public QSGClipNode
{
public:
    ClipNode()
        : m_corners(QSGGeometry::defaultAttributes_Point2D(), 4)
    {
        setGeometry(&m_corners);
        setIsRectangular(true);
    }
    void clip(const QRectF &r)
    {
        if (r == clipRect())
            return;
        QSGGeometry::updateRectGeometry(&m_corners, r);
        setClipRect(r);
        markDirty(DirtyGeometry);
    }

private:
    QSGGeometry m_corners;
};

// The item: its ground, and the rows cut at the grid's edges while the view stands between two rows.
class PaneNode : public ClipNode
{
public:
    explicit PaneNode(QQuickWindow *window)
        : ground(window->createRectangleNode())
        , frame(new ClipNode)
        , grid(new GridNode(window, window->rendererInterface()->graphicsApi() == QSGRendererInterface::Software))
    {
        appendChildNode(ground);
        appendChildNode(frame);
        frame->appendChildNode(grid);
    }
    QSGRectangleNode *ground;
    ClipNode *frame;
    GridNode *grid;
};

// One clock for every pane: an image's animation goes on when its session changes views.
quint64 milliseconds()
{
    return quint64(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count());
}

GhosttyMouseButton buttonOf(Qt::MouseButton button)
{
    switch (button) {
    case Qt::LeftButton: return GHOSTTY_MOUSE_BUTTON_LEFT;
    case Qt::RightButton: return GHOSTTY_MOUSE_BUTTON_RIGHT;
    case Qt::MiddleButton: return GHOSTTY_MOUSE_BUTTON_MIDDLE;
    case Qt::BackButton: return GHOSTTY_MOUSE_BUTTON_EIGHT;
    case Qt::ForwardButton: return GHOSTTY_MOUSE_BUTTON_NINE;
    default: return GHOSTTY_MOUSE_BUTTON_UNKNOWN;
    }
}

Qt::CursorShape shapeOf(int shape)
{
    switch (shape) {
    case GHOSTTY_MOUSE_SHAPE_TEXT: case GHOSTTY_MOUSE_SHAPE_VERTICAL_TEXT: return Qt::IBeamCursor;
    case GHOSTTY_MOUSE_SHAPE_HELP: return Qt::WhatsThisCursor;
    case GHOSTTY_MOUSE_SHAPE_POINTER: return Qt::PointingHandCursor;
    case GHOSTTY_MOUSE_SHAPE_PROGRESS: return Qt::BusyCursor;
    case GHOSTTY_MOUSE_SHAPE_WAIT: return Qt::WaitCursor;
    case GHOSTTY_MOUSE_SHAPE_CELL: case GHOSTTY_MOUSE_SHAPE_CROSSHAIR: return Qt::CrossCursor;
    case GHOSTTY_MOUSE_SHAPE_ALIAS: return Qt::DragLinkCursor;
    case GHOSTTY_MOUSE_SHAPE_COPY: return Qt::DragCopyCursor;
    case GHOSTTY_MOUSE_SHAPE_MOVE: case GHOSTTY_MOUSE_SHAPE_ALL_SCROLL: return Qt::SizeAllCursor;
    case GHOSTTY_MOUSE_SHAPE_NO_DROP: case GHOSTTY_MOUSE_SHAPE_NOT_ALLOWED: return Qt::ForbiddenCursor;
    case GHOSTTY_MOUSE_SHAPE_GRAB: return Qt::OpenHandCursor;
    case GHOSTTY_MOUSE_SHAPE_GRABBING: return Qt::ClosedHandCursor;
    case GHOSTTY_MOUSE_SHAPE_COL_RESIZE: return Qt::SplitHCursor;
    case GHOSTTY_MOUSE_SHAPE_ROW_RESIZE: return Qt::SplitVCursor;
    case GHOSTTY_MOUSE_SHAPE_N_RESIZE: case GHOSTTY_MOUSE_SHAPE_S_RESIZE: case GHOSTTY_MOUSE_SHAPE_NS_RESIZE: return Qt::SizeVerCursor;
    case GHOSTTY_MOUSE_SHAPE_E_RESIZE: case GHOSTTY_MOUSE_SHAPE_W_RESIZE: case GHOSTTY_MOUSE_SHAPE_EW_RESIZE: return Qt::SizeHorCursor;
    case GHOSTTY_MOUSE_SHAPE_NE_RESIZE: case GHOSTTY_MOUSE_SHAPE_SW_RESIZE: case GHOSTTY_MOUSE_SHAPE_NESW_RESIZE: return Qt::SizeBDiagCursor;
    case GHOSTTY_MOUSE_SHAPE_NW_RESIZE: case GHOSTTY_MOUSE_SHAPE_SE_RESIZE: case GHOSTTY_MOUSE_SHAPE_NWSE_RESIZE: return Qt::SizeFDiagCursor;
    default: return Qt::ArrowCursor;
    }
}

bool isModifier(int key)
{
    return (key >= Qt::Key_Shift && key <= Qt::Key_ScrollLock) || key == Qt::Key_AltGr || key == Qt::Key_Super_L || key == Qt::Key_Super_R || key == Qt::Key_Hyper_L
        || key == Qt::Key_Hyper_R || (key >= Qt::Key_Mode_switch && key <= Qt::Key_Mode_switch);
}

bool touches(const QList<RowSpan> &spans, int row)
{
    return std::any_of(spans.cbegin(), spans.cend(), [row](const RowSpan &s) { return s.row == row; });
}

} // namespace

TerminalView::TerminalView(QQuickItem *parent)
    : QQuickItem(parent)
{
    setFlag(ItemHasContents);
    setFlag(ItemAcceptsInputMethod);
    setAcceptedMouseButtons(Qt::AllButtons);
    setAcceptHoverEvents(true);
    setCursor(Qt::IBeamCursor);
    m_font.families = {QStringLiteral("monospace")};
    connect(&m_blink, &QTimer::timeout, this, [this] {
        m_blinkOn = !m_blinkOn;
        m_blinkTurned = true;
        polish();
    });
    m_settleTimer.setSingleShot(true);
    m_settleTimer.setInterval(kSettleAfterMs);
    connect(&m_settleTimer, &QTimer::timeout, this, &TerminalView::settle);
    m_settling.setEasingCurve(QEasingCurve::OutCubic);
    connect(&m_settling, &QVariantAnimation::valueChanged, this, [this](const QVariant &v) {
        const double before = m_settling.property("done").toDouble(), now = v.toDouble();
        m_settling.setProperty("done", now);
        scrollPixels(now - before);
    });
    m_play.setSingleShot(true);
    connect(&m_play, &QTimer::timeout, this, [this] { polish(); });
    m_dragScroll.setInterval(kDragScrollMs);
    connect(&m_dragScroll, &QTimer::timeout, this, [this] {
        if (!gesture(GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_AUTOSCROLL_TICK, m_dragAt, m_dragModifiers, 0))
            m_dragScroll.stop();
        polish();
    });
    m_speech.setSingleShot(true);
    m_speech.setInterval(kSpeechMs);
    connect(&m_speech, &QTimer::timeout, this, &TerminalView::speak);
}

TerminalView::~TerminalView()
{
    setSession(nullptr);
}

void TerminalView::registerType()
{
    qmlRegisterType<TerminalView>("Grassfield.Terminal", 1, 0, "TerminalView");
    installAccessibility();
}

void TerminalView::setSession(Session *s)
{
    if (m_session == s)
        return;
    endGesture();
    if (m_session) {
        m_session->setKeyboard(false);
        disconnect(m_session, nullptr, this, nullptr);
    }
    m_session = s;
    m_rows.clear();
    m_overlay = {};
    m_images.clear();
    m_pixels.clear();
    m_uploaded.clear();
    m_imagesSeen = 0;
    m_imagesChanged = m_rowsChanged = true;
    m_shift = 0;
    m_down.clear();
    m_reported = {};
    m_spoken.clear();
    m_spokenCaret = -1;
    setLink({});
    if (s) {
        connect(s, &Session::output, this, [this] {
            if (isVisible())
                polish();
        });
        connect(s, &Session::matchesChanged, this, [this] { polish(); });
        connect(s, &Session::runningChanged, this, [this] {
            updateInputMethod(Qt::ImEnabled);
            polish();
        });
        connect(s, &Session::pointerShapeChanged, this, &TerminalView::updatePointer);
        connect(s, &QObject::destroyed, this, [this] {
            ghostty_selection_gesture_free(m_gesture, nullptr); // what it held in the engine went with it
            m_gesture = nullptr;
            m_dragScroll.stop();
            m_selecting = false;
        });
        if (hasActiveFocus())
            s->setKeyboard(true);
    }
    m_measure = true;
    redraw();
    updatePointer();
    emit sessionChanged();
}

void TerminalView::redraw()
{
    m_all = true;
    polish();
    update();
}

// --- the frame ---------------------------------------------------------------------------------------------------------------

void TerminalView::geometryChange(const QRectF &now, const QRectF &before)
{
    QQuickItem::geometryChange(now, before);
    if (now.size() != before.size())
        m_measure = true;
    polish();
    update();
}

void TerminalView::itemChange(ItemChange change, const ItemChangeData &data)
{
    switch (change) {
    case ItemVisibleHasChanged:
        if (data.boolValue) {
            m_measure = true;
            redraw();
        } else {
            m_blink.stop();
            m_play.stop();
        }
        break;
    case ItemDevicePixelRatioHasChanged:
        m_measure = true;
        redraw();
        break;
    case ItemSceneChange:
        disconnect(m_frames);
        if (data.window) {
            // The rows start on a whole pixel of the screen wherever the item is moved to, and by whom.
            m_frames = connect(data.window, &QQuickWindow::afterAnimating, this, [this] {
                if (isVisible() && gridOrigin() != m_origin)
                    update();
            });
            m_measure = true;
            redraw();
        }
        break;
    default: break;
    }
    QQuickItem::itemChange(change, data);
}

QPointF TerminalView::gridOrigin() const
{
    const QPointF corner = mapToScene(QPointF()) * m_ratio;
    return QPointF(std::round(corner.x() + m_padding * m_ratio), std::round(corner.y() + m_padding * m_ratio)) - corner;
}

// The rows name glyphs of an atlas that is no more: a hidden pane may be painted again before it is drawn again.
void TerminalView::forgetRows()
{
    m_rows.clear();
    m_all = m_rowsChanged = true;
}

void TerminalView::measure()
{
    const double ratio = window()->effectiveDevicePixelRatio();
    FontChoice font = m_font;
    font.pixelSize = qMax(1, qRound(m_fontSize * ratio));
    if (!m_glyphs || !(m_glyphs->choice() == font)) {
        if (m_glyphs)
            disconnect(m_glyphs.get(), nullptr, this, nullptr);
        m_glyphs = Glyphs::shared(font);
        connect(m_glyphs.get(), &Glyphs::evicted, this, [this] {
            forgetRows();
            if (isVisible()) {
                polish();
                update();
            }
        });
        forgetRows();
    }
    m_ratio = ratio;
    const double margins = 2 * std::round(m_padding * ratio);
    const int columns = int((width() * ratio - margins) / m_glyphs->cellWidth), lines = int((height() * ratio - margins) / m_glyphs->cellHeight);
    if (columns < 1 || lines < 1)
        return; // not laid out yet
    m_measure = false;
    // A hidden pane follows when it is shown; one that has not started yet starts at its size.
    if (isVisible() || !m_session->running()) {
        m_session->resize(columns, lines, m_glyphs->cellWidth, m_glyphs->cellHeight);
        m_shift = 0;
    }
    m_columns = m_session->columns();
    m_lines = m_session->rows();
    emit gridChanged();
}

void TerminalView::updatePolish()
{
    if (!m_session || !window())
        return;
    if (m_measure)
        measure();
    if (isVisible() && m_glyphs && m_columns > 0)
        drawRows();
}

void TerminalView::drawRows()
{
    playImages();
    bool changed = false, readsImages = false, tracking = false;
    GhosttyTerminalScrollbar bar{};
    bool following = true;
    Link link;
    {
        Session::Frame frame(m_session);
        // Beside the frame, from the same moment.
        GhosttyTerminal engine = m_session->engine();
        ghostty_terminal_get(engine, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar);
        ghostty_terminal_get(engine, GHOSTTY_TERMINAL_DATA_VIEWPORT_ACTIVE, &following);
        ghostty_terminal_get(engine, GHOSTTY_TERMINAL_DATA_MOUSE_TRACKING, &tracking);
        GridOverlay overlay;
        overlay.matches = m_session->visibleMatches();
        overlay.preedit = m_overlay.preedit;
        if (!m_link.address.isEmpty() && m_hovered)
            link = linkUnder(cellAt(m_hover)); // the text under the pointer may have moved
        overlay.links = link.spans;
        frame.ready();

        GhosttyRenderState state = frame.state();
        GhosttyRenderStateDirty dirty = GHOSTTY_RENDER_STATE_DIRTY_FULL;
        GhosttyRenderStateCursor c = GHOSTTY_INIT_SIZED(GhosttyRenderStateCursor);
        GhosttyRenderStateColors colors = GHOSTTY_INIT_SIZED(GhosttyRenderStateColors);
        uint16_t lines = 0;
        ghostty_render_state_get(state, GHOSTTY_RENDER_STATE_DATA_DIRTY, &dirty);
        ghostty_render_state_get(state, GHOSTTY_RENDER_STATE_DATA_CURSOR, &c);
        ghostty_render_state_get(state, GHOSTTY_RENDER_STATE_DATA_COLORS, &colors);
        ghostty_render_state_get(state, GHOSTTY_RENDER_STATE_DATA_ROWS, &lines);

        const bool focused = hasActiveFocus();
        m_cursorBlinks = c.blinking && c.visible && focused && m_overlay.preedit.isEmpty();
        const bool blinksNow = m_motion && m_cursorBlinks && m_blinksSince.isValid() && m_blinksSince.elapsed() < kBlinkForMs;
        GridCursor cursor;
        cursor.visible = c.visible && c.viewport_has_value && m_session->running();
        cursor.shown = cursor.visible && (m_blinkOn || !blinksNow);
        cursor.x = c.viewport_has_value ? c.viewport_x - (c.wide_tail ? 1 : 0) : -1;
        cursor.y = c.viewport_has_value ? c.viewport_y : -1;
        cursor.shape = c.visual_style;
        cursor.full = focused;
        cursor.thickness = qMax(1, qRound(m_cursorThickness * m_ratio));
        cursor.outline = qMax(1, qRound(m_ratio));
        overlay.blinkOff = m_motion && !m_blinkOn;

        const auto premultiplied = [](const QColor &color) { return qPremultiply(color.rgba()); };
        m_colors.cursor = colors.cursor_has_value ? qRgb(colors.cursor.r, colors.cursor.g, colors.cursor.b) : qRgb(colors.foreground.r, colors.foreground.g, colors.foreground.b);
        m_colors.cursorText = premultiplied(m_cursorText);
        m_colors.selection = premultiplied(m_selection);
        m_colors.selectionText = premultiplied(m_selectedText);
        m_colors.match = premultiplied(m_match);
        m_colors.currentMatch = premultiplied(m_currentMatch);
        m_colors.matchText = premultiplied(m_matchText);
        m_colors.currentMatchText = premultiplied(m_currentMatchText);

        const bool all = m_all || dirty == GHOSTTY_RENDER_STATE_DIRTY_FULL || m_rows.size() != size_t(lines) + 1;
        const bool cursorChanged = cursor != m_cursor, spansChanged = overlay.matches != m_overlay.matches || overlay.links != m_overlay.links;
        m_rows.resize(size_t(lines) + 1);
        m_builder.begin(state, m_glyphs, m_colors, cursor, overlay);
        bool below = false;
        m_textBlinks = false;
        while (m_builder.nextRow()) {
            const int y = m_builder.rowAt();
            if (y < 0 || y > lines)
                continue;
            below = below || y == lines;
            Row &row = m_rows[size_t(y)];
            if (all || m_builder.rowIsDirty() || (cursorChanged && (y == cursor.y || y == m_cursor.y)) || (m_blinkTurned && row.blinks)
                || (spansChanged && (touches(overlay.matches, y) || touches(m_overlay.matches, y) || touches(overlay.links, y) || touches(m_overlay.links, y)))) {
                m_builder.build(&row);
                changed = true;
            }
            m_textBlinks = m_textBlinks || row.blinks;
        }
        if (!below) { // nothing under the last row: the view cannot stand between two
            changed = changed || !m_rows.back().marks.empty() || !m_rows.back().grounds.empty();
            m_rows.back() = Row();
            m_shift = 0;
        }
        const bool moved = cursor.x != m_cursor.x || cursor.y != m_cursor.y;
        m_cursor = cursor;
        m_overlay = overlay;
        m_all = m_blinkTurned = false;
        ghostty_render_state_clean(state);

        uint64_t images = 0;
        ghostty_render_state_get(state, GHOSTTY_RENDER_STATE_DATA_IMAGE_PLACEMENTS_GENERATION, &images);
        if (images != m_imagesSeen || m_imagesLost) {
            m_imagesSeen = images;
            m_imagesLost = false;
            readImages(state);
            readsImages = true;
        }
        if (moved && focused)
            QMetaObject::invokeMethod(this, [this] { updateInputMethod(Qt::ImCursorRectangle); }, Qt::QueuedConnection);
    }
    if (readsImages)
        copyPixels(); // with the engine again, which is never waited for with a frame in hand
    if (m_glyphs->full())
        m_glyphs->evict(); // every pane that shows it builds its rows again, this one too
    m_rowsChanged = m_rowsChanged || changed;
    update();

    setBlinking(m_motion && (m_textBlinks || (m_cursorBlinks && m_blinksSince.isValid() && m_blinksSince.elapsed() < kBlinkForMs)));
    QRectF spot;
    if (m_cursor.y >= 0 && m_cursor.visible) {
        const qreal thickness = m_cursor.thickness / m_ratio;
        spot = cellRect(m_cursor.y, m_cursor.x);
        if (m_cursor.shape == GHOSTTY_CURSOR_STYLE_BAR)
            spot.setWidth(thickness);
        else if (m_cursor.shape == GHOSTTY_CURSOR_STYLE_UNDERLINE)
            spot.setTop(spot.bottom() - thickness);
    }
    const int shape = m_cursor.shape == GHOSTTY_CURSOR_STYLE_BAR ? 2 : m_cursor.shape == GHOSTTY_CURSOR_STYLE_UNDERLINE ? 3 : m_cursor.full ? 0 : 1;
    if (spot != m_cursorSpot || shape != m_cursorShape) {
        m_cursorSpot = spot;
        m_cursorShape = shape;
        emit cursorMoved();
    }
    const QColor ground = QColor::fromRgb(m_builder.ground());
    if (ground != m_ground) {
        m_ground = ground;
        emit groundChanged();
    }
    const double total = double(qMax<quint64>(1, bar.total));
    setScroll((double(bar.offset) + m_shift / m_glyphs->cellHeight) / total, qMin(1.0, double(bar.len) / total), following);
    if (!(link == m_link))
        setLink(link);
    if (tracking != m_tracking) {
        m_tracking = tracking;
        updatePointer();
    }
    if (QAccessible::isActive() && !m_speech.isActive())
        m_speech.start();
}

QSGNode *TerminalView::updatePaintNode(QSGNode *old, UpdatePaintNodeData *)
{
    auto *node = static_cast<PaneNode *>(old);
    if (!node) {
        node = new PaneNode(window());
        m_rowsChanged = true;
        if (!m_uploaded.isEmpty()) { // the images went with the node before: they are read again for the next frame
            QMetaObject::invokeMethod(this, [this] {
                m_uploaded.clear();
                m_imagesLost = true;
                polish();
            }, Qt::QueuedConnection);
        }
    }
    const QRectF bounds = boundingRect();
    node->clip(bounds);
    node->ground->setRect(bounds);
    node->ground->setColor(m_ground);
    m_origin = gridOrigin();
    if (!m_glyphs)
        return node;
    const int shift = qRound(m_shift);
    node->frame->clip(shift ? QRectF(m_origin / m_ratio, QSizeF(m_columns * m_glyphs->cellWidth, m_lines * m_glyphs->cellHeight) / m_ratio) : bounds);
    node->grid->place(m_origin - QPointF(0, shift), m_ratio);
    if (m_rowsChanged)
        node->grid->setRows(m_rows, m_glyphs);
    if (m_imagesChanged)
        node->grid->setImages(m_images, m_pixels);
    m_rowsChanged = m_imagesChanged = false;
    m_pixels.clear();
    return node;
}

// --- images ------------------------------------------------------------------------------------------------------------------

void TerminalView::readImages(GhosttyRenderState state)
{
    m_images.clear();
    GhosttyRenderStateImageIterator it = nullptr;
    if (ghostty_render_state_image_iterator_new(nullptr, &it) != GHOSTTY_SUCCESS)
        return;
    if (ghostty_render_state_get(state, GHOSTTY_RENDER_STATE_DATA_IMAGE_ITERATOR, &it) == GHOSTTY_SUCCESS) {
        while (m_images.size() < kImagesMax && ghostty_render_state_image_iterator_next(it)) {
            const auto get = [it](GhosttyRenderStateImageData key, auto value) {
                ghostty_render_state_image_get(it, key, &value);
                return value;
            };
            PlacedImage i;
            i.id = get(GHOSTTY_RENDER_STATE_IMAGE_DATA_IMAGE_ID, uint32_t(0));
            i.generation = get(GHOSTTY_RENDER_STATE_IMAGE_DATA_IMAGE_GENERATION, uint64_t(0));
            i.layer = get(GHOSTTY_RENDER_STATE_IMAGE_DATA_LAYER, GhosttyImageLayer());
            i.z = get(GHOSTTY_RENDER_STATE_IMAGE_DATA_Z, int32_t(0));
            const double column = get(GHOSTTY_RENDER_STATE_IMAGE_DATA_VIEWPORT_COL, int32_t(0)), row = get(GHOSTTY_RENDER_STATE_IMAGE_DATA_VIEWPORT_ROW, int32_t(0));
            i.target = QRectF(column * m_glyphs->cellWidth + get(GHOSTTY_RENDER_STATE_IMAGE_DATA_CELL_OFFSET_X, uint32_t(0)),
                              row * m_glyphs->cellHeight + get(GHOSTTY_RENDER_STATE_IMAGE_DATA_CELL_OFFSET_Y, uint32_t(0)),
                              get(GHOSTTY_RENDER_STATE_IMAGE_DATA_PIXEL_WIDTH, uint32_t(0)), get(GHOSTTY_RENDER_STATE_IMAGE_DATA_PIXEL_HEIGHT, uint32_t(0)));
            i.source = QRectF(get(GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_X, uint32_t(0)), get(GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_Y, uint32_t(0)),
                              get(GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_WIDTH, uint32_t(0)), get(GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_HEIGHT, uint32_t(0)));
            if (!i.target.isEmpty() && !i.source.isEmpty())
                m_images << i;
        }
    }
    ghostty_render_state_image_iterator_free(it);
}

void TerminalView::copyPixels()
{
    QHash<quint32, quint64> kept;
    {
        Session::Hold hold(m_session);
        GhosttyKittyGraphics storage = nullptr;
        ghostty_terminal_get(m_session->engine(), GHOSTTY_TERMINAL_DATA_KITTY_GRAPHICS, &storage);
        for (const PlacedImage &placed : std::as_const(m_images)) {
            if (kept.contains(placed.id))
                continue;
            const auto known = m_uploaded.constFind(placed.id);
            if (known != m_uploaded.constEnd() && *known == placed.generation) {
                kept.insert(placed.id, *known);
                continue;
            }
            const GhosttyKittyGraphicsImage image = storage ? ghostty_kitty_graphics_image(storage, placed.id) : nullptr;
            uint32_t w = 0, h = 0;
            uint64_t generation = 0;
            GhosttyKittyImageFormat format = GHOSTTY_KITTY_IMAGE_FORMAT_RGBA;
            GhosttyString bytes{};
            const auto get = [image](GhosttyKittyGraphicsImageData key, void *out) { return ghostty_kitty_graphics_image_get(image, key, out) == GHOSTTY_SUCCESS; };
            if (!image || !get(GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_WIDTH, &w) || !get(GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_HEIGHT, &h) || !get(GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_FORMAT, &format)
                || !get(GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_GENERATION, &generation) || !get(GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_PIXELS, &bytes))
                continue; // gone since the frame, or its data is wrong: the next frame knows
            const int channels = format == GHOSTTY_KITTY_IMAGE_FORMAT_RGB ? 3 : format == GHOSTTY_KITTY_IMAGE_FORMAT_GRAY ? 1 : format == GHOSTTY_KITTY_IMAGE_FORMAT_GRAY_ALPHA ? 2 : 4;
            if (size_t(w) * h * size_t(channels) > bytes.len)
                continue;
            QImage pixels;
            if (channels == 2) {
                pixels = QImage(int(w), int(h), QImage::Format_RGBA8888_Premultiplied);
                const uint8_t *in = bytes.ptr;
                for (int y = 0; y < pixels.height(); ++y) {
                    uchar *out = pixels.scanLine(y);
                    for (int x = 0; x < pixels.width(); ++x, in += 2, out += 4) {
                        out[0] = out[1] = out[2] = uchar(in[0] * in[1] / 255);
                        out[3] = in[1];
                    }
                }
            } else {
                const QImage::Format as = channels == 3 ? QImage::Format_RGB888 : channels == 1 ? QImage::Format_Grayscale8 : QImage::Format_RGBA8888;
                pixels = QImage(bytes.ptr, int(w), int(h), qsizetype(w) * channels, as).convertToFormat(QImage::Format_RGBA8888_Premultiplied);
            }
            m_pixels.insert(placed.id, pixels);
            kept.insert(placed.id, generation);
        }
    }
    m_uploaded = kept;
    m_imagesChanged = true;
}

void TerminalView::playImages()
{
    if (m_images.isEmpty() || !m_motion || m_play.isActive())
        return;
    Session::Hold hold(m_session);
    GhosttyKittyGraphics storage = nullptr;
    ghostty_terminal_get(m_session->engine(), GHOSTTY_TERMINAL_DATA_KITTY_GRAPHICS, &storage);
    const quint64 now = milliseconds();
    uint64_t next = 0;
    if (storage && ghostty_kitty_graphics_animation_tick(storage, now, &next) == GHOSTTY_SUCCESS)
        m_play.start(int(qBound(qint64(kAnimationMs), qint64(next - now), qint64(60000))));
}

// --- blinking ----------------------------------------------------------------------------------------------------------------

void TerminalView::setBlinking(bool on)
{
    const int period = QGuiApplication::styleHints()->cursorFlashTime();
    if (on && period > 0) {
        if (!m_blink.isActive())
            m_blink.start(period / 2);
        return;
    }
    m_blink.stop();
    if (!m_blinkOn) { // never at rest in its dark half
        m_blinkOn = m_blinkTurned = true;
        QMetaObject::invokeMethod(this, [this] { polish(); }, Qt::QueuedConnection);
    }
}

// --- scrolling ---------------------------------------------------------------------------------------------------------------

void TerminalView::setScroll(double position, double extent, bool following)
{
    if (qFuzzyCompare(1 + position, 1 + m_position) && qFuzzyCompare(extent, m_extent) && following == m_following)
        return;
    m_position = position;
    m_extent = extent;
    m_following = following;
    emit scrollChanged();
}

void TerminalView::scrollPixels(double down)
{
    if (!m_session || !m_glyphs || down == 0)
        return;
    const double cell = m_glyphs->cellHeight;
    double shift = m_shift + down;
    const double rows = std::floor(shift / cell);
    shift -= rows * cell;
    {
        Session::Hold hold(m_session);
        GhosttyTerminalScrollbar bar{};
        ghostty_terminal_get(m_session->engine(), GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar);
        const double last = double(bar.total) - double(bar.len);
        double to = double(bar.offset) + rows;
        if (to < 0 || to >= last) {
            to = qBound(0.0, to, qMax(0.0, last));
            shift = 0;
        }
        GhosttyTerminalScrollViewport v{};
        if (to >= last) {
            v.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM;
        } else {
            v.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA;
            v.value.delta = intptr_t(to - double(bar.offset));
        }
        ghostty_terminal_scroll_viewport(m_session->engine(), v);
    }
    m_shift = shift;
    polish();
}

void TerminalView::settle()
{
    m_settleTimer.stop();
    if (m_shift == 0 || !m_glyphs || m_settling.state() == QAbstractAnimation::Running)
        return;
    const double left = m_shift < m_glyphs->cellHeight / 2.0 ? -m_shift : m_glyphs->cellHeight - m_shift;
    if (!m_motion || m_settleDuration <= 0) {
        scrollPixels(left);
        return;
    }
    m_settling.setProperty("done", 0.0);
    m_settling.setStartValue(0.0);
    m_settling.setEndValue(left);
    m_settling.setDuration(m_settleDuration);
    m_settling.start();
}

void TerminalView::scrollLines(int lines)
{
    if (m_glyphs)
        scrollPixels(double(lines) * m_glyphs->cellHeight);
}

void TerminalView::scrollPages(qreal pages)
{
    if (m_glyphs) // one line stays, to read on from
        scrollPixels(pages * qMax(1, m_lines - 1) * m_glyphs->cellHeight);
}

void TerminalView::scrollTo(qreal position)
{
    if (!m_session || !m_glyphs)
        return;
    GhosttyTerminalScrollbar bar{};
    {
        Session::Hold hold(m_session);
        ghostty_terminal_get(m_session->engine(), GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar);
    }
    scrollPixels((position * double(bar.total) - double(bar.offset)) * m_glyphs->cellHeight - m_shift);
}

void TerminalView::scrollToTop()
{
    scrollTo(0);
}

void TerminalView::scrollToBottom()
{
    if (!m_session)
        return;
    {
        Session::Hold hold(m_session);
        GhosttyTerminalScrollViewport v{};
        v.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM;
        ghostty_terminal_scroll_viewport(m_session->engine(), v);
    }
    m_settling.stop();
    m_shift = 0;
    polish();
}

void TerminalView::scrollToPrompt(int prompts)
{
    if (!m_session)
        return;
    {
        Session::Hold hold(m_session);
        GhosttyTerminalScrollViewport v{};
        v.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA_PROMPT;
        v.value.delta_prompt = prompts;
        ghostty_terminal_scroll_viewport(m_session->engine(), v);
    }
    m_settling.stop();
    m_shift = 0;
    polish();
}

// --- the keyboard ------------------------------------------------------------------------------------------------------------

void TerminalView::key(QKeyEvent *e, bool press)
{
    e->accept(); // every key is the program's; the app's own shortcuts were looked at before
    if (!m_session)
        return;
    if (m_hovered && (e->key() == Qt::Key_Control || e->key() == Qt::Key_Shift)) {
        const Qt::KeyboardModifier own = e->key() == Qt::Key_Control ? Qt::ControlModifier : Qt::ShiftModifier;
        lookForLink(m_hover, press ? e->modifiers() | own : e->modifiers() & ~Qt::KeyboardModifiers(own));
    }
    if (press && adjustSelection(*e))
        return;
    const quint32 id = e->nativeScanCode() ? e->nativeScanCode() : quint32(e->key());
    if (press)
        m_down.insert(id);
    else if (!e->isAutoRepeat() && !m_down.remove(id))
        return; // the end of a key whose beginning was a shortcut
    QByteArray bytes;
    {
        Session::Hold hold(m_session);
        bytes = m_input.key(m_session->engine(), *e, press);
    }
    if (bytes.isEmpty())
        return;
    if (!m_session->running()) {
        if (press && !e->isAutoRepeat())
            emit closeAsked();
        return;
    }
    m_session->write(bytes);
    if (press && !isModifier(e->key()))
        typed();
}

void TerminalView::typed()
{
    m_session->clearSelection();
    if (!m_following || m_shift != 0)
        scrollToBottom();
    m_blinksSince.restart();
    if (!m_blinkOn) {
        m_blinkOn = m_blinkTurned = true;
        polish();
    }
    if (m_blink.isActive())
        m_blink.start(); // a whole bright half after each key
    else if (m_cursorBlinks)
        polish();
}

bool TerminalView::adjustSelection(const QKeyEvent &e)
{
    if (!m_session->hasSelection() || (e.modifiers() & ~Qt::KeypadModifier) != Qt::ShiftModifier)
        return false;
    GhosttySelectionAdjust how;
    switch (e.key()) {
    case Qt::Key_Left: how = GHOSTTY_SELECTION_ADJUST_LEFT; break;
    case Qt::Key_Right: how = GHOSTTY_SELECTION_ADJUST_RIGHT; break;
    case Qt::Key_Up: how = GHOSTTY_SELECTION_ADJUST_UP; break;
    case Qt::Key_Down: how = GHOSTTY_SELECTION_ADJUST_DOWN; break;
    default: return false;
    }
    double row = -1;
    GhosttyTerminalScrollbar bar{};
    {
        Session::Hold hold(m_session);
        GhosttyTerminal engine = m_session->engine();
        GhosttySelection selection{};
        if (ghostty_terminal_get(engine, GHOSTTY_TERMINAL_DATA_SELECTION, &selection) != GHOSTTY_SUCCESS || ghostty_terminal_selection_adjust(engine, &selection, how) != GHOSTTY_SUCCESS)
            return false;
        GhosttyPointCoordinate end{};
        if (ghostty_terminal_point_from_grid_ref(engine, &selection.end, GHOSTTY_POINT_TAG_SCREEN, &end) == GHOSTTY_SUCCESS)
            row = end.y;
        ghostty_terminal_get(engine, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar);
        m_session->setSelection(&selection);
    }
    // The end that moves stays in view.
    if (row >= 0 && row < double(bar.offset))
        scrollLines(int(row - double(bar.offset)));
    else if (row >= double(bar.offset + bar.len))
        scrollLines(int(row - double(bar.offset + bar.len)) + 1);
    return true;
}

void TerminalView::inputMethodEvent(QInputMethodEvent *e)
{
    e->accept();
    if (!m_session)
        return;
    if (e->preeditString() != m_overlay.preedit) {
        m_overlay.preedit = e->preeditString();
        redraw();
    }
    if (!e->commitString().isEmpty() && m_session->running()) {
        m_session->write(e->commitString().toUtf8());
        typed();
    }
}

QRectF TerminalView::cellRect(int row, int column) const
{
    const QPointF at = (gridOrigin() + QPointF(column * m_glyphs->cellWidth, row * m_glyphs->cellHeight - m_shift)) / m_ratio;
    return QRectF(at, QSizeF(m_glyphs->cellWidth, m_glyphs->cellHeight) / m_ratio);
}

QVariant TerminalView::inputMethodQuery(Qt::InputMethodQuery query) const
{
    switch (query) {
    case Qt::ImEnabled: return m_session && m_session->running();
    case Qt::ImHints: return int(Qt::ImhNoAutoUppercase | Qt::ImhNoPredictiveText);
    case Qt::ImCursorRectangle: return m_glyphs && m_cursor.y >= 0 ? cellRect(m_cursor.y, m_cursor.x) : QRectF();
    default: return QQuickItem::inputMethodQuery(query);
    }
}

void TerminalView::focusInEvent(QFocusEvent *e)
{
    QQuickItem::focusInEvent(e);
    if (m_session)
        m_session->setKeyboard(true);
    m_blinksSince.restart();
    m_blinkOn = true;
    polish();
}

void TerminalView::focusOutEvent(QFocusEvent *e)
{
    QQuickItem::focusOutEvent(e);
    if (m_session)
        m_session->setKeyboard(false);
    m_down.clear();
    polish();
}

// --- the pointer -------------------------------------------------------------------------------------------------------------

QPointF TerminalView::inGrid(QPointF position) const
{
    return position * m_ratio - gridOrigin() + QPointF(0, m_shift);
}

QPoint TerminalView::cellAt(QPointF position) const
{
    const QPointF at = inGrid(position);
    return QPoint(qBound(0, int(std::floor(at.x() / m_glyphs->cellWidth)), qMax(0, m_columns - 1)), qBound(0, int(std::floor(at.y() / m_glyphs->cellHeight)), qMax(0, m_lines - 1)));
}

bool TerminalView::toProgram(Qt::KeyboardModifiers modifiers) const
{
    if (modifiers & Qt::ShiftModifier)
        return false;
    Session::Hold hold(m_session);
    bool tracking = false;
    ghostty_terminal_get(m_session->engine(), GHOSTTY_TERMINAL_DATA_MOUSE_TRACKING, &tracking);
    return tracking && m_session->running();
}

void TerminalView::report(GhosttyMouseAction action, GhosttyMouseButton button, Qt::KeyboardModifiers modifiers, QPointF position)
{
    GhosttyMouseEncoderSize size{};
    size.size = sizeof size;
    size.screen_width = uint32_t(m_columns * m_glyphs->cellWidth);
    size.screen_height = uint32_t(m_lines * m_glyphs->cellHeight);
    size.cell_width = uint32_t(m_glyphs->cellWidth);
    size.cell_height = uint32_t(m_glyphs->cellHeight);
    QPointF at = inGrid(position);
    at = QPointF(qBound(0.0, at.x(), double(size.screen_width) - 1), qBound(0.0, at.y(), double(size.screen_height) - 1));
    QByteArray bytes;
    {
        Session::Hold hold(m_session);
        bytes = m_input.pointer(m_session->engine(), action, button, modifiers, at, m_reported != Qt::NoButton, size);
    }
    if (!bytes.isEmpty())
        m_session->write(bytes);
}

void TerminalView::mousePressEvent(QMouseEvent *e)
{
    e->accept();
    forceActiveFocus(Qt::MouseFocusReason);
    if (!m_session || !m_glyphs)
        return;
    if (e->button() == Qt::LeftButton) {
        lookForLink(e->position(), e->modifiers());
        m_pressedLink = m_link.address;
        if (!m_pressedLink.isEmpty())
            return;
    }
    if (toProgram(e->modifiers())) {
        m_reported |= e->button();
        report(GHOSTTY_MOUSE_ACTION_PRESS, buttonOf(e->button()), e->modifiers(), e->position());
        return;
    }
    if (e->button() == Qt::LeftButton) {
        m_selecting = true;
        m_dragAt = e->position();
        m_dragModifiers = e->modifiers();
        // Shift moves the end of the selection there is, as a drag that goes on.
        const bool extends = (e->modifiers() & Qt::ShiftModifier) && m_gesture && m_session->hasSelection();
        gesture(extends ? GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_DRAG : GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_PRESS, e->position(), e->modifiers(), e->timestamp());
    } else if (e->button() == Qt::MiddleButton) {
        QClipboard *clipboard = QGuiApplication::clipboard();
        const QString text = clipboard->supportsSelection() ? clipboard->text(QClipboard::Selection) : m_session->selectedText();
        if (!text.isEmpty())
            emit pasteAsked(text);
    } else if (e->button() == Qt::RightButton) {
        emit menuAsked(e->position().x(), e->position().y());
    }
}

void TerminalView::mouseMoveEvent(QMouseEvent *e)
{
    e->accept();
    m_hover = e->position();
    if (!m_session || !m_glyphs)
        return;
    if (m_reported) {
        const Qt::MouseButton held = m_reported & Qt::LeftButton ? Qt::LeftButton : m_reported & Qt::RightButton ? Qt::RightButton : Qt::MiddleButton;
        report(GHOSTTY_MOUSE_ACTION_MOTION, buttonOf(held), e->modifiers(), e->position());
        return;
    }
    if (!m_selecting)
        return;
    m_dragAt = e->position();
    m_dragModifiers = e->modifiers();
    if (!gesture(GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_DRAG, e->position(), e->modifiers(), e->timestamp()))
        m_dragScroll.stop();
    else if (!m_dragScroll.isActive())
        m_dragScroll.start();
}

void TerminalView::mouseReleaseEvent(QMouseEvent *e)
{
    e->accept();
    if (!m_session || !m_glyphs)
        return;
    if (e->button() == Qt::LeftButton && !m_pressedLink.isEmpty()) {
        const QString pressed = m_pressedLink;
        m_pressedLink.clear();
        lookForLink(e->position(), e->modifiers());
        if (m_link.address == pressed)
            emit linkActivated(pressed);
        return;
    }
    if (m_reported & e->button()) {
        m_reported &= ~Qt::MouseButtons(e->button());
        report(GHOSTTY_MOUSE_ACTION_RELEASE, buttonOf(e->button()), e->modifiers(), e->position());
        return;
    }
    if (e->button() != Qt::LeftButton || !m_selecting)
        return;
    m_selecting = false;
    m_dragScroll.stop();
    gesture(GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_RELEASE, e->position(), e->modifiers(), e->timestamp());
    QClipboard *clipboard = QGuiApplication::clipboard();
    if (m_session->hasSelection() && clipboard->supportsSelection())
        clipboard->setText(m_session->selectedText(), QClipboard::Selection); // for the middle button, here and in other apps
}

void TerminalView::mouseUngrabEvent()
{
    m_selecting = false;
    m_dragScroll.stop();
    m_reported = {};
    m_pressedLink.clear();
}

bool TerminalView::gesture(GhosttySelectionGestureEventType type, QPointF position, Qt::KeyboardModifiers modifiers, quint64 timestamp)
{
    if (!m_session || !m_glyphs)
        return false;
    Session::Hold hold(m_session);
    GhosttyTerminal engine = m_session->engine();
    GhosttySelectionGestureEvent event = nullptr;
    if (!m_gesture && ghostty_selection_gesture_new(nullptr, &m_gesture) != GHOSTTY_SUCCESS)
        return false;
    if (ghostty_selection_gesture_event_new(nullptr, &event, type) != GHOSTTY_SUCCESS)
        return false;
    const auto set = [event](GhosttySelectionGestureEventOption option, const void *value) { ghostty_selection_gesture_event_set(event, option, value); };
    const QPoint cell = cellAt(position);
    GhosttyPoint point{};
    point.tag = GHOSTTY_POINT_TAG_VIEWPORT;
    point.value.coordinate = {uint16_t(cell.x()), uint32_t(cell.y())};
    GhosttyGridRef ref{};
    if (type == GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_AUTOSCROLL_TICK)
        set(GHOSTTY_SELECTION_GESTURE_EVENT_OPT_VIEWPORT, &point.value.coordinate);
    else if (ghostty_terminal_grid_ref(engine, point, &ref) == GHOSTTY_SUCCESS)
        set(GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REF, &ref);
    if (type != GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_RELEASE) {
        const QPointF at = inGrid(position);
        const GhosttySurfacePosition surface{at.x(), at.y()};
        set(GHOSTTY_SELECTION_GESTURE_EVENT_OPT_POSITION, &surface);
    }
    if (type == GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_PRESS) {
        const uint64_t now = timestamp * 1000000, interval = uint64_t(QGuiApplication::styleHints()->mouseDoubleClickInterval()) * 1000000;
        const double distance = m_glyphs->cellWidth;
        set(GHOSTTY_SELECTION_GESTURE_EVENT_OPT_TIME_NS, &now);
        set(GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REPEAT_INTERVAL_NS, &interval);
        set(GHOSTTY_SELECTION_GESTURE_EVENT_OPT_REPEAT_DISTANCE, &distance);
    } else if (type != GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_RELEASE) {
        const GhosttySelectionGestureGeometry geometry{uint32_t(m_columns), uint32_t(m_glyphs->cellWidth), 0, uint32_t(m_lines * m_glyphs->cellHeight)};
        const bool rectangle = modifiers & Qt::AltModifier;
        set(GHOSTTY_SELECTION_GESTURE_EVENT_OPT_GEOMETRY, &geometry);
        set(GHOSTTY_SELECTION_GESTURE_EVENT_OPT_RECTANGLE, &rectangle);
    }
    GhosttySelection selection{};
    const GhosttyResult result = ghostty_selection_gesture_event(m_gesture, engine, event, &selection);
    ghostty_selection_gesture_event_free(event);
    if (result == GHOSTTY_SUCCESS)
        m_session->setSelection(&selection);
    else if (type == GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_PRESS || type == GHOSTTY_SELECTION_GESTURE_EVENT_TYPE_DRAG)
        m_session->clearSelection();
    GhosttySelectionGestureAutoscroll scroll = GHOSTTY_SELECTION_GESTURE_AUTOSCROLL_NONE;
    ghostty_selection_gesture_get(m_gesture, engine, GHOSTTY_SELECTION_GESTURE_DATA_AUTOSCROLL, &scroll);
    return scroll != GHOSTTY_SELECTION_GESTURE_AUTOSCROLL_NONE;
}

void TerminalView::endGesture()
{
    m_dragScroll.stop();
    m_selecting = false;
    if (!m_gesture)
        return;
    if (m_session) {
        Session::Hold hold(m_session);
        ghostty_selection_gesture_free(m_gesture, m_session->engine());
    } else {
        ghostty_selection_gesture_free(m_gesture, nullptr);
    }
    m_gesture = nullptr;
}

void TerminalView::wheelEvent(QWheelEvent *e)
{
    e->accept();
    if (!m_session || !m_glyphs)
        return;
    const bool precise = !e->pixelDelta().isNull();
    const QPointF notches = QPointF(e->angleDelta()) / QWheelEvent::DefaultDeltasPerStep;
    const QPointF pixels = precise ? QPointF(e->pixelDelta()) * m_ratio : notches * kWheelLines * m_glyphs->cellHeight;
    const bool program = toProgram(e->modifiers());
    if (!program && !(m_session->mode(GHOSTTY_MODE_MOUSE_ALTERNATE_SCROLL) && [this] {
            Session::Hold hold(m_session);
            GhosttyTerminalScreen screen = GHOSTTY_TERMINAL_SCREEN_PRIMARY;
            ghostty_terminal_get(m_session->engine(), GHOSTTY_TERMINAL_DATA_ACTIVE_SCREEN, &screen);
            return screen == GHOSTTY_TERMINAL_SCREEN_ALTERNATE;
        }())) {
        m_wheel = {};
        m_settling.stop();
        scrollPixels(-pixels.y());
        if (e->phase() == Qt::ScrollEnd)
            settle();
        else
            m_settleTimer.start();
        return;
    }
    // Steps for the program: a notch is one, and so is a row's height under two fingers.
    const QPointF steps = precise ? pixels / m_glyphs->cellHeight : program ? notches : notches * kWheelLines;
    if (steps.y() * m_wheel.y() < 0)
        m_wheel.setY(0);
    if (steps.x() * m_wheel.x() < 0)
        m_wheel.setX(0);
    m_wheel += steps;
    const int up = int(m_wheel.y()), left = int(m_wheel.x());
    m_wheel -= QPointF(left, up);
    if (program) {
        for (int i = 0; i < qMin(qAbs(up), 100); ++i)
            report(GHOSTTY_MOUSE_ACTION_PRESS, up > 0 ? GHOSTTY_MOUSE_BUTTON_FOUR : GHOSTTY_MOUSE_BUTTON_FIVE, e->modifiers(), e->position());
        for (int i = 0; i < qMin(qAbs(left), 100); ++i)
            report(GHOSTTY_MOUSE_ACTION_PRESS, left > 0 ? GHOSTTY_MOUSE_BUTTON_SIX : GHOSTTY_MOUSE_BUTTON_SEVEN, e->modifiers(), e->position());
    } else if (up != 0) {
        QByteArray arrow;
        {
            Session::Hold hold(m_session);
            arrow = m_input.arrow(m_session->engine(), up > 0 ? GHOSTTY_KEY_ARROW_UP : GHOSTTY_KEY_ARROW_DOWN);
        }
        m_session->write(arrow.repeated(qMin(qAbs(up), 100)));
    }
}

void TerminalView::hoverMoveEvent(QHoverEvent *e)
{
    m_hover = e->position();
    m_hovered = true;
    if (!m_session || !m_glyphs)
        return;
    if (m_tracking && toProgram(e->modifiers()))
        report(GHOSTTY_MOUSE_ACTION_MOTION, GHOSTTY_MOUSE_BUTTON_UNKNOWN, e->modifiers(), e->position());
    lookForLink(e->position(), e->modifiers());
}

void TerminalView::hoverLeaveEvent(QHoverEvent *)
{
    m_hovered = false;
    setLink({});
}

void TerminalView::updatePointer()
{
    if (!m_link.address.isEmpty())
        setCursor(Qt::PointingHandCursor);
    else if (m_tracking && m_session && m_session->pointerShape() == GHOSTTY_MOUSE_SHAPE_TEXT)
        setCursor(Qt::ArrowCursor); // the program answers to clicks: this is no text to select
    else
        setCursor(shapeOf(m_session ? m_session->pointerShape() : GHOSTTY_MOUSE_SHAPE_TEXT));
}

// --- links -------------------------------------------------------------------------------------------------------------------

QString TerminalView::link() const
{
    return linkText(m_link.address);
}

void TerminalView::setLink(const Link &link)
{
    if (link == m_link)
        return;
    const bool renamed = link.address != m_link.address;
    m_link = link;
    polish();
    if (renamed) {
        updatePointer();
        emit linkChanged();
    }
}

void TerminalView::lookForLink(QPointF position, Qt::KeyboardModifiers modifiers)
{
    m_hover = position;
    const QPointF at = m_glyphs ? inGrid(position) : QPointF(-1, -1);
    const bool inside = at.x() >= 0 && at.y() >= 0 && at.x() < m_columns * m_glyphs->cellWidth && at.y() < m_lines * m_glyphs->cellHeight;
    // A program that takes the pointer keeps Ctrl+click too; Shift takes it back.
    const bool asked = m_session && inside && (modifiers & Qt::ControlModifier) && (!m_tracking || (modifiers & Qt::ShiftModifier));
    setLink(asked ? linkUnder(cellAt(position)) : Link());
}

QString TerminalView::linkAt(qreal x, qreal y) const
{
    return m_session && m_glyphs ? linkUnder(cellAt(QPointF(x, y))).address : QString();
}

TerminalView::Link TerminalView::linkUnder(QPoint cell) const
{
    struct Spot {
        qint64 row;
        int column;
        qsizetype from; // in the text
    };
    Session::Hold hold(m_session);
    GhosttyTerminal engine = m_session->engine();
    GhosttyTerminalScrollbar bar{};
    ghostty_terminal_get(engine, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar);
    const int columns = m_session->columns();
    const auto refAt = [engine](qint64 row, int column, GhosttyGridRef *ref) {
        GhosttyPoint point{};
        point.tag = GHOSTTY_POINT_TAG_SCREEN;
        point.value.coordinate = {uint16_t(column), uint32_t(row)};
        return ghostty_terminal_grid_ref(engine, point, ref) == GHOSTTY_SUCCESS;
    };
    const auto wraps = [&refAt](qint64 row, GhosttyRowData which) {
        GhosttyGridRef ref{};
        GhosttyRow raw{};
        bool is = false;
        return refAt(row, 0, &ref) && ghostty_grid_ref_row(&ref, &raw) == GHOSTTY_SUCCESS && ghostty_row_get(raw, which, &is) == GHOSTTY_SUCCESS && is;
    };
    const auto addressAt = [&refAt](qint64 row, int column) {
        GhosttyGridRef ref{};
        size_t n = 0;
        if (!refAt(row, column, &ref) || ghostty_grid_ref_hyperlink_uri(&ref, nullptr, 0, &n) == GHOSTTY_INVALID_VALUE || n == 0)
            return QByteArray();
        QByteArray out(qsizetype(n), Qt::Uninitialized);
        return ghostty_grid_ref_hyperlink_uri(&ref, reinterpret_cast<uint8_t *>(out.data()), n, &n) == GHOSTTY_SUCCESS ? out : QByteArray();
    };
    // The whole line, as it was before the pane's width cut it.
    const qint64 at = qint64(bar.offset) + cell.y();
    qint64 first = at, last = at;
    while (at - first < kLinkRows && first > 0 && wraps(first, GHOSTTY_ROW_DATA_WRAP_CONTINUATION))
        --first;
    while (last - at < kLinkRows && last + 1 < qint64(bar.total) && wraps(last, GHOSTTY_ROW_DATA_WRAP))
        ++last;

    std::vector<Spot> spots;
    QString text;
    size_t here = 0;
    for (qint64 row = first; row <= last; ++row) {
        for (int column = 0; column < columns; ++column) {
            GhosttyGridRef ref{};
            uint32_t codepoints[16];
            size_t n = 0;
            if (row == at && column == cell.x())
                here = spots.size();
            spots.push_back({row, column, text.size()});
            GhosttyCell raw{};
            GhosttyCellWide wide = GHOSTTY_CELL_WIDE_NARROW;
            if (refAt(row, column, &ref) && ghostty_grid_ref_cell(&ref, &raw) == GHOSTTY_SUCCESS)
                ghostty_cell_get(raw, GHOSTTY_CELL_DATA_WIDE, &wide);
            if (wide == GHOSTTY_CELL_WIDE_SPACER_TAIL || wide == GHOSTTY_CELL_WIDE_SPACER_HEAD)
                continue;
            if (ghostty_grid_ref_graphemes(&ref, codepoints, 16, &n) == GHOSTTY_SUCCESS && n > 0)
                text += QString::fromUcs4(reinterpret_cast<const char32_t *>(codepoints), qsizetype(n));
            else
                text += QLatin1Char(' ');
        }
    }
    if (here >= spots.size())
        return {};

    Link link;
    size_t from = here, to = here; // cells, both included
    if (const QByteArray address = addressAt(at, cell.x()); !address.isEmpty()) {
        link.address = QString::fromUtf8(address);
        while (from > 0 && addressAt(spots[from - 1].row, spots[from - 1].column) == address)
            --from;
        while (to + 1 < spots.size() && addressAt(spots[to + 1].row, spots[to + 1].column) == address)
            ++to;
    } else {
        const FoundLink found = terminal::linkAt(text, spots[here].from);
        // One that goes on past what was read would open another address than the one it shows.
        const bool cut = (found.from == 0 && first > 0 && wraps(first, GHOSTTY_ROW_DATA_WRAP_CONTINUATION)) || (found.from + found.length >= text.size() && wraps(last, GHOSTTY_ROW_DATA_WRAP));
        if (found.isNull() || cut)
            return {};
        link.address = found.address;
        while (from > 0 && spots[from - 1].from >= found.from)
            --from;
        while (to + 1 < spots.size() && spots[to + 1].from < found.from + found.length)
            ++to;
    }
    for (size_t i = from; i <= to; ++i) {
        const int row = int(spots[i].row - qint64(bar.offset));
        if (row < 0 || row > m_lines)
            continue;
        if (!link.spans.isEmpty() && link.spans.constLast().row == row)
            link.spans.last().to = spots[i].column;
        else
            link.spans << RowSpan{row, spots[i].column, spots[i].column, false};
    }
    return link;
}

// --- screen readers ----------------------------------------------------------------------------------------------------------

void TerminalView::speak()
{
    if (!m_session || !QAccessible::isActive())
        return;
    int caret = -1;
    const QString now = m_session->screenText(&caret);
    const QString before = m_spoken;
    m_spoken = now;
    const int caretBefore = m_spokenCaret;
    m_spokenCaret = caret;
    announce(this, before, now, caret != caretBefore ? caret : -1);
}

} // namespace terminal
