// The plugin of the widget style (ADR-0129): the key "grassfield" of QStyleFactory. The session names it in the platform theme (StyleNames) and in the
// kdeglobals of its own configuration (packaging/xdg-config); a style the user chose wins over both.
#include "GrassfieldStyle.hpp"

#include <QtWidgets/QStylePlugin>

class GrassfieldStylePlugin : public QStylePlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QStyleFactoryInterface_iid FILE "grassfield-style.json")

public:
    QStyle *create(const QString &key) override
    {
        return key.compare(QLatin1String("grassfield"), Qt::CaseInsensitive) == 0 ? new grassfield::qtstyle::GrassfieldStyle : nullptr;
    }
};

#include "StylePlugin.moc"
