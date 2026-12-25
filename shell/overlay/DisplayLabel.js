.pragma library

// A display's name for a person, as Settings > Displays and the Window menu give it (AppMenuModel.outputLabel, M23): the built-in
// panel, else its model, else its connector; two displays of one model keep their connector beside it. `screens`: [{name, model}];
// `builtIn`: the words for the built-in panel. Unit-tested in tests/unit/tst_sharepicker.qml.
function of(name, screens, builtIn) {
    if (/^(eDP|LVDS|DSI)-/.test(name))
        return builtIn;
    const list = screens || [];
    const s = list.find(x => x.name === name);
    const model = s && typeof s.model === "string" ? s.model.trim() : "";
    if (model === "")
        return name;
    return list.filter(x => (x.model || "").trim() === model).length > 1 ? model + " (" + name + ")" : model;
}
