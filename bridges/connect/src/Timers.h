#pragma once

#include <QTimer>

#include <utility>

namespace gf::connect {

    // A timer that is not needed any more. deleteLater() alone is not enough: on a busy machine it can be due already, and it would
    // fire once more, for something that is gone, before it is deleted.
    inline void retire(QTimer* timer) {
        if (!timer)
            return;
        timer->stop();
        timer->deleteLater();
    }

} // namespace gf::connect
