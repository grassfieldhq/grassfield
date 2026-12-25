.pragma library

// The rows of Stop an App (pure logic, ForceQuitPanel.qml): one per process, since that is what is stopped. An app that draws all
// its windows from one process (a browser, an editor) is one row with their count; two processes of one app (two terminals) are
// two rows, each named by its window's title. `windows`: [{pid, appId, title}] in the order of the window list; a window whose
// process is not known yet (pid 0) stays with the others of its app. Returns [{key, pid, appId, count, title, first}]: `first` is
// the index of its first window; `title` is "" unless the app has several rows. Unit-tested in tests/unit/tst_forcequitrows.qml.
function group(windows) {
    const rows = [];
    const byKey = new Map();
    windows.forEach((w, i) => {
        const key = w.pid > 1 ? "pid:" + w.pid : "app:" + w.appId;
        const row = byKey.get(key);
        if (row) {
            row.count++;
            return;
        }
        const made = {key: key, pid: w.pid > 1 ? w.pid : 0, appId: w.appId, count: 1, title: w.title || "", first: i};
        byKey.set(key, made);
        rows.push(made);
    });
    for (const row of rows) {
        if (rows.filter(r => r.appId === row.appId).length < 2)
            row.title = "";
    }
    return rows;
}
