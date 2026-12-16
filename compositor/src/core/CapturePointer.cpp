#include "CapturePointer.hpp"

namespace gf::capturepointer {

    Change next(bool shown, bool armed, bool toolbarMapped) {
        const bool want = armed && toolbarMapped;
        if (want == shown)
            return Change::None;
        return want ? Change::Show : Change::Hide;
    }

} // namespace gf::capturepointer
