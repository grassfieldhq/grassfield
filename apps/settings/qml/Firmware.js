.pragma library

// Firmware updates (audit 2, A11-41; Updates > Firmware): what fwupd knows, read and parsed. No I/O here.
//   READ     what waits, from what fwupd already has: it asks nothing of the network and changes nothing;
//   REFRESH  the maker's list brought up to date (fwupd's own polkit action, granted to the person at the computer);
// Installing is Omarchy's command in its terminal (Setups.js "firmware"), which fetches the list again and asks before each part.

var READ = ["fwupdmgr", "get-updates", "--json", "--no-metadata-check", "--no-unreported-check"];
var REFRESH = ["fwupdmgr", "refresh", "--force", "--json"];

// The parts with something newer: [{name, vendor, from, to}]; null when the text is not fwupd's answer (it did not start, it is a list
// of errors). A part without a name of its own is named by its maker.
function parseUpdates(text) {
    let j;
    try {
        j = JSON.parse(String(text));
    } catch (e) {
        return null;
    }
    if (j === null || typeof j !== "object" || !Array.isArray(j.Devices))
        return null;
    const word = v => typeof v === "string" ? v.replace(/[\x00-\x1f\x7f]/g, " ").trim().substring(0, 80) : "";
    const out = [];
    for (const d of j.Devices.slice(0, 64)) {
        if (d === null || typeof d !== "object" || !Array.isArray(d.Releases) || d.Releases.length === 0)
            continue;
        const release = d.Releases[0];
        const to = release !== null && typeof release === "object" ? word(release.Version) : "";
        const name = word(d.Name) || word(d.Vendor);
        if (to === "" || name === "")
            continue;
        out.push({name: name, vendor: word(d.Vendor), from: word(d.Version), to: to});
    }
    return out;
}
