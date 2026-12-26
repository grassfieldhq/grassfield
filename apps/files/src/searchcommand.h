#pragma once

#include <QByteArray>
#include <QStringList>

#include <functional>

// `grassfield-files --search LOCATION`: a search of Files without a window, for the shell's Search (ADR-0027, amendment 2). LOCATION is
// a grassfield-search:/ address (SearchLogic), the one a Files window opens to show the same files with their rules. Standard output
// has one JSON object a line, as the files are found: {"path":…,"when":<ms>}, `when` the date the rules speak of (the last change
// without one); then {"done":true,"lacks":[…]}, what the answer lacks: "results", "items", "contents", "texts" (FileSearch::Lack).
namespace SearchCommand
{

// Runs it on the current event loop. `arguments`: what follows --search. 0 when the search ended, 2 for a usage error.
int run(const QStringList &arguments, const std::function<void(const QByteArray &)> &print);

} // namespace SearchCommand
