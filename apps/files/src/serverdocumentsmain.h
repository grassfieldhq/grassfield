#pragma once

class QCoreApplication;

// `grassfield-files --server-documents`: sends the working copies of servers' documents back (ServerDocumentKeeper) and says, in
// notifications, what could not be sent and where it is. Returns the process's exit status.
namespace ServerDocuments
{
int keep(QCoreApplication &app);
}
