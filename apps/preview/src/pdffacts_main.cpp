// grassfield-pdf-facts FILE: what a PDF says of itself, as one line of JSON: {"pages": 12, "title": "…", "author": "…"}. Nothing and 1
// when it cannot be read (damaged, or protected by a password).
//
// Files runs it inside bubblewrap for the item it shows (ADR-0087): a PDF received is not trusted (R-6.13.6), so QtPdf never reads one
// in Files itself. A program of its own, not an option of the viewer, which loads QtPdf only when it shows a PDF.
#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPdfDocument>

#include <cstdio>

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    const QStringList arguments = QCoreApplication::arguments();
    if (arguments.size() != 2)
        return 2;
    QPdfDocument document;
    if (document.load(arguments.at(1)) != QPdfDocument::Error::None)
        return 1;
    const QJsonObject facts{{QStringLiteral("pages"), document.pageCount()},
                            {QStringLiteral("title"), document.metaData(QPdfDocument::MetaDataField::Title).toString()},
                            {QStringLiteral("author"), document.metaData(QPdfDocument::MetaDataField::Author).toString()}};
    const QByteArray line = QJsonDocument(facts).toJson(QJsonDocument::Compact) + '\n';
    return std::fwrite(line.constData(), 1, size_t(line.size()), stdout) == size_t(line.size()) ? 0 : 1;
}
