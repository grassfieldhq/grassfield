#pragma once

#include "layermodel.h"
#include "toolcontroller.h"
#include "undostack.h"

#include <QAbstractItemModel>
#include <QColor>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

// The drawing of Draw on Screen (ADR-0079 section 5, R-6.14.10; docs/specs/capture-suite.md § 3.5): the tools, the undo stack and
// the scene model of the capture editor (apps/screenshot/src, compiled into this module, not copied), without its document: nothing
// here reads or writes a file. A module of its own because the shell has no compiled code but Grassfield.I18n, and imports this one
// only when somebody draws. The scene is the editor's ShapeScene.qml, which this module installs beside itself.
//
// Points are logical pixels in the coordinates the shell chooses (one drawing covers every display), so widths are the tokens' own.
class ScreenDrawing : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // One of tools(); another name is ignored. A stroke in progress is given up.
    Q_PROPERTY(QString tool READ tool WRITE setTool NOTIFY toolChanged)
    // What the next shape is drawn with. The highlighter is highlighterFactor times as wide as the pen, at highlighterOpacity.
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY styleChanged)
    Q_PROPERTY(qreal strokeWidth READ strokeWidth WRITE setStrokeWidth NOTIFY styleChanged)
    Q_PROPERTY(qreal highlighterFactor READ highlighterFactor WRITE setHighlighterFactor NOTIFY styleChanged)
    Q_PROPERTY(qreal highlighterOpacity READ highlighterOpacity WRITE setHighlighterOpacity NOTIFY styleChanged)
    // The shapes, for ShapeScene.
    Q_PROPERTY(QAbstractItemModel *layers READ layers CONSTANT)
    Q_PROPERTY(bool empty READ empty NOTIFY drawingChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY drawingChanged)

public:
    explicit ScreenDrawing(QObject *parent = nullptr);

    // The four tools of Draw on Screen, a part of the editor's.
    static QStringList tools();

    QString tool() const { return m_tools.tool(); }
    void setTool(const QString &tool);
    QColor color() const { return QColor(m_tools.style().color); }
    void setColor(const QColor &color);
    qreal strokeWidth() const { return m_tools.style().width; }
    void setStrokeWidth(qreal width);
    qreal highlighterFactor() const { return m_tools.style().highlightFactor; }
    void setHighlighterFactor(qreal factor);
    qreal highlighterOpacity() const { return m_tools.style().highlightOpacity; }
    void setHighlighterOpacity(qreal opacity);

    QAbstractItemModel *layers() { return &m_model; }
    bool empty() const { return m_undo.layers().isEmpty(); }
    bool canUndo() const { return m_undo.canUndo(); }

    // The pointer: a press starts a shape, moves draw it out, the release keeps it (one step of undo). `constrain` (Shift) keeps an
    // arrow or a marker on a 45-degree line and a rectangle square.
    Q_INVOKABLE void press(qreal x, qreal y);
    Q_INVOKABLE void move(qreal x, qreal y, bool constrain);
    Q_INVOKABLE void release(qreal x, qreal y, bool constrain);
    // Gives up the shape in progress.
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void undo();
    // Everything goes, the steps too: nothing of a drawing outlives it.
    Q_INVOKABLE void clear();

signals:
    void toolChanged();
    void styleChanged();
    void drawingChanged();

private:
    void changed();

    screenshot::UndoStack m_undo;
    screenshot::ToolController m_tools{&m_undo};
    LayerModel m_model;
    QTimer m_flush; // a stroke is previewed once a frame, not at every sample of the pointer (as in the editor)
};
