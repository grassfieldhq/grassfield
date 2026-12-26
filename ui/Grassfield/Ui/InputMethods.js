.pragma library

// Input methods: what turns keys into Japanese, Chinese or Korean (ADR-0097). Omarchy installs them and runs fcitx5
// (default/input-methods/presets.json, omarchy-setup-input); fcitx5 keeps the ones in use in its profile, which the shell's Input menu
// and Settings > Keyboard > Input Sources read. Pure functions, tested in tests/unit/tst_inputmethods.qml.

// Omarchy's five, by fcitx5's own name. A name is shown through qsTranslate("InputMethods", name); `also` holds the words a search finds
// it by, in its own language.
const METHODS = [
    {id: "mozc", name: QT_TRANSLATE_NOOP("InputMethods", "Japanese (Mozc)"), label: "あ", also: "日本語 nihongo kana kanji"},
    {id: "pinyin", name: QT_TRANSLATE_NOOP("InputMethods", "Chinese, simplified (Pinyin)"), label: "拼", also: "中文 简体 拼音 zhongwen"},
    {id: "chewing", name: QT_TRANSLATE_NOOP("InputMethods", "Chinese, traditional (Zhuyin)"), label: "注", also: "中文 繁體 注音 bopomofo taiwan"},
    {id: "cangjie5", name: QT_TRANSLATE_NOOP("InputMethods", "Chinese, traditional (Cangjie)"), label: "倉", also: "中文 繁體 倉頡 hong kong"},
    {id: "hangul", name: QT_TRANSLATE_NOOP("InputMethods", "Korean (Hangul)"), label: "한", also: "한국어 한글 hangugeo"}
];

function known(id) {
    return METHODS.find(m => m.id === id) || null;
}

// The English name of a method, fcitx5's own for one Omarchy does not offer.
function name(id) {
    const m = known(id);
    return m !== null ? m.name : String(id);
}

// What the menu bar shows for it: fcitx5's label when it gave one, else ours, else the start of its name.
function label(id, given) {
    const own = String(given || "").trim();
    if (own !== "" && own.length <= 4)
        return own;
    const m = known(id);
    return m !== null ? m.label : String(id).substring(0, 2).toUpperCase();
}

function validName(s) {
    return typeof s === "string" && /^[A-Za-z0-9][A-Za-z0-9_@.-]{0,63}$/.test(s);
}

// fcitx5's profile (~/.config/fcitx5/profile): {group, layout, items: [{id, layout}]} of the first group in its order, null when there is
// none. Lines that are not "[section]" or "key=value" are passed over.
function parseProfile(text) {
    const sections = {};
    let current = null;
    for (const raw of String(text === undefined || text === null ? "" : text).substring(0, 65536).split("\n")) {
        const line = raw.trim();
        const head = /^\[([^\]]+)\]$/.exec(line);
        if (head) {
            current = sections[head[1]] = {};
            continue;
        }
        const pair = /^([A-Za-z0-9 ]+?)\s*=\s*(.*)$/.exec(line);
        if (pair && current !== null)
            current[pair[1]] = pair[2].replace(/^"(.*)"$/, "$1");
    }
    const groups = Object.keys(sections).filter(k => /^Groups\/\d+$/.test(k));
    if (groups.length === 0)
        return null;
    const first = sections["GroupOrder"] ? sections["GroupOrder"]["0"] : undefined;
    const key = groups.find(k => sections[k].Name === first) || groups[0];
    const items = [];
    for (let i = 0; sections[key + "/Items/" + i] !== undefined; i++) {
        const item = sections[key + "/Items/" + i];
        if (validName(item.Name))
            items.push({id: item.Name, layout: validName(item.Layout) ? item.Layout : ""});
    }
    return {group: sections[key].Name || "", layout: sections[key]["Default Layout"] || "", items: items};
}

// The input methods of a profile, without its plain keyboards ("keyboard-fr").
function engines(profile) {
    return profile ? profile.items.map(i => i.id).filter(id => id.indexOf("keyboard-") !== 0) : [];
}

// Its plain keyboard, which gives the keys back to the layouts; "" for none.
function direct(profile) {
    const item = profile ? profile.items.find(i => i.id.indexOf("keyboard-") === 0) : undefined;
    return item ? item.id : "";
}

const CONTROLLER = ["busctl", "--user", "call", "org.fcitx.Fcitx5", "/controller", "org.fcitx.Fcitx.Controller1"];

// The request that takes `id` out of the profile's group (fcitx5 owns the file while it runs), null when it is not there or the names are
// not ones fcitx5 writes; then `saveArgv`, which has it kept.
function removeArgv(profile, id) {
    if (!profile || engines(profile).indexOf(id) < 0 || !/^[^\u0000-\u001f\u007f]{1,64}$/.test(profile.group) || !validName(profile.layout))
        return null;
    const rest = profile.items.filter(i => i.id !== id);
    if (rest.length === 0)
        return null;
    return CONTROLLER.concat(["SetInputMethodGroupInfo", "ssa(ss)", profile.group, profile.layout, String(rest.length)],
        rest.reduce((all, i) => all.concat([i.id, i.layout]), []));
}

const SAVE_ARGV = CONTROLLER.concat(["Save"]);
