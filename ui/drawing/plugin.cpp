// QML plugin of Grassfield.Drawing (screendrawing.h): it only registers the module's types.
#include <QtQml/qqmlextensionplugin.h>

extern void qml_register_types_Grassfield_Drawing();

class GrassfieldDrawingPlugin : public QQmlEngineExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlEngineExtensionInterface_iid)
public:
    explicit GrassfieldDrawingPlugin(QObject *parent = nullptr)
        : QQmlEngineExtensionPlugin(parent)
    {
        volatile auto registration = &qml_register_types_Grassfield_Drawing;
        Q_UNUSED(registration);
    }
};

#include "plugin.moc"
