#include "kiopromptlogic.h"

#include "operationerror.h"

#include <QCoreApplication>
#include <QTextDocumentFragment>

#include <kio/global.h> // KIO::Error

#include <kio/workerbase.h> // ButtonCode

namespace KioPromptLogic
{

ConflictButtons conflictButtons(KIO::RenameDialog_Options options)
{
    ConflictButtons b;
    b.replace = options.testFlag(KIO::RenameDialog_Overwrite) && !options.testFlag(KIO::RenameDialog_OverwriteItself);
    b.keepBoth = !options.testFlag(KIO::RenameDialog_NoRename);
    b.skip = options.testFlag(KIO::RenameDialog_Skip);
    b.resume = options.testFlag(KIO::RenameDialog_Resume);
    b.applyToAll = options.testFlag(KIO::RenameDialog_MultipleItems);
    return b;
}

KIO::RenameDialog_Result conflictResult(KIO::RenameDialog_Options options, ConflictChoice choice, bool applyToAll)
{
    const ConflictButtons b = conflictButtons(options);
    const bool all = applyToAll && b.applyToAll;
    switch (choice) {
    case ConflictChoice::KeepBoth:
        return b.keepBoth ? (all ? KIO::Result_AutoRename : KIO::Result_Rename) : KIO::Result_Cancel;
    case ConflictChoice::Skip:
        return b.skip ? (all ? KIO::Result_AutoSkip : KIO::Result_Skip) : KIO::Result_Cancel;
    case ConflictChoice::Replace:
        return b.replace ? (all ? KIO::Result_OverwriteAll : KIO::Result_Overwrite) : KIO::Result_Cancel;
    case ConflictChoice::Resume: // renamedialog.cpp:730-737
        return b.resume ? (all ? KIO::Result_ResumeAll : KIO::Result_Resume) : KIO::Result_Cancel;
    case ConflictChoice::Stop:
        break;
    }
    return KIO::Result_Cancel;
}

SkipButtons skipButtons(KIO::SkipDialog_Options options)
{
    SkipButtons b;
    b.rename = options.testFlag(KIO::SkipDialog_Replace_Invalid_Chars);
    b.retry = !options.testFlag(KIO::SkipDialog_Hide_Retry) && !b.rename;
    b.skip = options.testFlag(KIO::SkipDialog_MultipleItems);
    b.applyToAll = options.testFlag(KIO::SkipDialog_MultipleItems);
    return b;
}

KIO::SkipDialog_Result skipResult(KIO::SkipDialog_Options options, SkipChoice choice, bool applyToAll)
{
    const SkipButtons b = skipButtons(options);
    const bool all = applyToAll && b.applyToAll;
    switch (choice) {
    case SkipChoice::Skip:
        return b.skip ? (all ? KIO::Result_AutoSkip : KIO::Result_Skip) : KIO::Result_Cancel;
    case SkipChoice::Rename:
        return b.rename ? (all ? KIO::Result_ReplaceAllInvalidChars : KIO::Result_ReplaceInvalidChars) : KIO::Result_Cancel;
    case SkipChoice::Retry:
        return b.retry ? KIO::Result_Retry : KIO::Result_Cancel;
    case SkipChoice::Stop:
        break;
    }
    return KIO::Result_Cancel;
}

using Ask = KIO::AskUserActionInterface;

MessageButtons messageButtons(Ask::MessageDialogType type)
{
    MessageButtons b;
    switch (type) {
    case Ask::QuestionTwoActions:
        b.secondary = true;
        break;
    case Ask::QuestionTwoActionsCancel:
        b.secondary = true;
        b.cancel = true;
        break;
    case Ask::WarningTwoActions:
        b.secondary = true;
        b.warning = true;
        break;
    case Ask::WarningTwoActionsCancel:
        b.secondary = true;
        b.cancel = true;
        b.warning = true;
        break;
    case Ask::WarningContinueCancel:
        b.cancel = true;
        b.warning = true;
        break;
    case Ask::Information:
    case Ask::Error:
        b.okOnly = true;
        break;
    }
    return b;
}

// As KIO's WidgetsAskUserActionHandler::requestUserMessageBox maps KMessageDialog's buttons.
int messageResult(Ask::MessageDialogType type, MessageButton button)
{
    const MessageButtons b = messageButtons(type);
    switch (button) {
    case MessageButton::Ok:
        return b.okOnly ? KIO::WorkerBase::Ok : 0;
    case MessageButton::Primary:
        if (b.okOnly)
            return 0;
        return type == Ask::WarningContinueCancel ? KIO::WorkerBase::Continue : KIO::WorkerBase::PrimaryAction;
    case MessageButton::Secondary:
        return b.secondary ? KIO::WorkerBase::SecondaryAction : 0;
    case MessageButton::Cancel:
        return b.cancel ? KIO::WorkerBase::Cancel : 0;
    }
    return 0;
}

int certificateFollowUpAnswer(bool alwaysTrust)
{
    return alwaysTrust ? KIO::WorkerBase::PrimaryAction : KIO::WorkerBase::SecondaryAction;
}

bool deleteNeedsAsking(Ask::DeletionType deletionType, Ask::ConfirmationType confirmationType)
{
    if (confirmationType == Ask::ForceConfirmation)
        return true;
    return deletionType != Ask::Trash;
}

QString plainText(const QString &text)
{
    const QString plain = Qt::mightBeRichText(text) ? QTextDocumentFragment::fromHtml(text).toPlainText() : text;
    QString out;
    out.reserve(plain.size());
    for (const QChar c : plain) {
        const char16_t u = c.unicode();
        if ((u >= 0x202A && u <= 0x202E) || (u >= 0x2066 && u <= 0x2069) || u == 0x2028 || u == 0x2029)
            out += QStringLiteral("<U+%1>").arg(uint(u), 4, 16, QLatin1Char('0')).toUpper();
        else if (u == u'\n' || u == u'\t' || !(u < 0x20 || u == 0x7F || (u >= 0x80 && u < 0xA0)))
            out += c;
    }
    return out;
}

QString folderError(int kioError, const QString &server, const QString &said)
{
    if (!server.isEmpty())
        kioError = OperationError::serverError(kioError, said);
    const auto named = [&server](const char *without, const char *with) {
        return server.isEmpty() ? QCoreApplication::translate("FolderModel", without) : QCoreApplication::translate("FolderModel", with).arg(server);
    };
    switch (kioError) {
    case KIO::ERR_USER_CANCELED:
    case KIO::ERR_ABORTED:
        return QString(); // stopped on purpose: nothing went wrong
    case KIO::ERR_DOES_NOT_EXIST:
    case KIO::ERR_MALFORMED_URL:
        return QCoreApplication::translate("FolderModel", "This folder can’t be found.");
    case KIO::ERR_ACCESS_DENIED:
    case KIO::ERR_CANNOT_ENTER_DIRECTORY:
        return QCoreApplication::translate("FolderModel", "You don’t have permission to see what’s in this folder.");
    case KIO::ERR_CANNOT_OPEN_FOR_READING:
    case KIO::ERR_CANNOT_READ:
        return QCoreApplication::translate("FolderModel", "This folder can’t be read.");
    case KIO::ERR_IS_FILE:
        return QCoreApplication::translate("FolderModel", "This is a file, not a folder.");
    case KIO::ERR_UNKNOWN_HOST:
        return named(QT_TRANSLATE_NOOP("FolderModel", "The server can’t be found."), QT_TRANSLATE_NOOP("FolderModel", "The server “%1” can’t be found. Check its name and your network connection."));
    case KIO::ERR_CANNOT_CONNECT:
    case KIO::ERR_CONNECTION_BROKEN:
    case KIO::ERR_SERVER_TIMEOUT:
        return named(QT_TRANSLATE_NOOP("FolderModel", "The server isn’t responding."), QT_TRANSLATE_NOOP("FolderModel", "The server “%1” isn’t responding. It may be off, or on another network."));
    case KIO::ERR_CANNOT_LOGIN:
    case KIO::ERR_CANNOT_AUTHENTICATE:
        return named(QT_TRANSLATE_NOOP("FolderModel", "The server didn’t accept the name or the password."), QT_TRANSLATE_NOOP("FolderModel", "The server “%1” didn’t accept the name or the password."));
    case KIO::ERR_CANNOT_MOUNT:
        return QCoreApplication::translate("FolderModel", "The disk can’t be opened.");
    case KIO::ERR_UNSUPPORTED_PROTOCOL:
        return QCoreApplication::translate("FolderModel", "Files can’t open this kind of location.");
    case KIO::ERR_WORKER_DIED:
        return QCoreApplication::translate("FolderModel", "This folder stopped responding. Try again.");
    default:
        return QCoreApplication::translate("FolderModel", "This folder can’t be shown.");
    }
}

} // namespace KioPromptLogic
