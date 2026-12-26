#pragma once

// One line per event on stderr (the journal under systemd). Never a device's name, a notification or a file name.

#include <QString>

#include <cstdio>

namespace gf::connect {

    inline void log(const QString& line) {
        std::fprintf(stderr, "grassfield-connect: %s\n", qPrintable(line));
        std::fflush(stderr);
    }

} // namespace gf::connect
