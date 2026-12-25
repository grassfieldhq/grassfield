// Readable failures: gtest prints a QString as a list of numbers.
#pragma once

#include <QString>
#include <ostream>

inline void PrintTo(const QString &s, std::ostream *out)
{
    *out << '"' << s.toStdString() << '"';
}
