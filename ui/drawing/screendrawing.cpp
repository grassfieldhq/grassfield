#include "screendrawing.h"

#include <QPointF>

ScreenDrawing::ScreenDrawing(QObject *parent) : QObject(parent)
{
    m_tools.setTool(QStringLiteral("pen"));
    m_tools.setDeferPreview(true);
    m_flush.setSingleShot(true);
    m_flush.setInterval(16);
    connect(&m_flush, &QTimer::timeout, this, [this] {
        if (m_tools.previewPending()) {
            m_tools.flushPreview();
            changed();
        }
    });
}

QStringList ScreenDrawing::tools()
{
    return {QStringLiteral("pen"), QStringLiteral("arrow"), QStringLiteral("rectangle"), QStringLiteral("highlighter")};
}

void ScreenDrawing::setTool(const QString &tool)
{
    if (tool == m_tools.tool() || !tools().contains(tool))
        return;
    cancel();
    m_tools.setTool(tool);
    emit toolChanged();
}

void ScreenDrawing::setColor(const QColor &color)
{
    const QString name = color.isValid() ? color.name(QColor::HexRgb) : QString();
    if (name == m_tools.style().color)
        return;
    m_tools.style().color = name;
    emit styleChanged();
}

void ScreenDrawing::setStrokeWidth(qreal width)
{
    m_tools.style().width = width;
    emit styleChanged();
}

void ScreenDrawing::setHighlighterFactor(qreal factor)
{
    m_tools.style().highlightFactor = factor;
    emit styleChanged();
}

void ScreenDrawing::setHighlighterOpacity(qreal opacity)
{
    m_tools.style().highlightOpacity = opacity;
    emit styleChanged();
}

void ScreenDrawing::changed()
{
    m_model.setLayers(m_undo.layers());
    emit drawingChanged();
}

void ScreenDrawing::press(qreal x, qreal y)
{
    // Without a colour a shape would draw nothing.
    if (!m_tools.style().color.isEmpty())
        m_tools.press(QPointF(x, y), 0);
}

void ScreenDrawing::move(qreal x, qreal y, bool constrain)
{
    if (!m_tools.busy())
        return;
    m_tools.move(QPointF(x, y), constrain);
    if (!m_tools.previewPending())
        changed();
    else if (!m_flush.isActive())
        m_flush.start();
}

void ScreenDrawing::release(qreal x, qreal y, bool constrain)
{
    if (!m_tools.busy())
        return;
    m_flush.stop();
    m_tools.release(QPointF(x, y), constrain);
    changed();
}

void ScreenDrawing::cancel()
{
    if (!m_tools.busy())
        return;
    m_flush.stop();
    m_tools.cancel();
    changed();
}

void ScreenDrawing::undo()
{
    cancel();
    if (m_undo.undo())
        changed();
}

void ScreenDrawing::clear()
{
    m_flush.stop();
    m_tools.cancel();
    m_undo.reset();
    changed();
}
