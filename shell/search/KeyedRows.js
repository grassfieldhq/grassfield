.pragma library

// The Search results list as a keyed model (audit B-05): the view's ListModel of {key, itemIndex, header} rows is brought in
// line with the new result keys by removes, moves and inserts, never rebuilt. A JS array as the ListView's model reset the view
// on every keystroke: every row delegate (icons, texts, the clipboard row's buttons) was destroyed and made again inside
// onTextChanged, and its icons reloaded. A row whose result stays keeps its delegate; only its itemIndex and header move.
// Keys are made unique (a repeated key gets "#<position>"), so two results with one key never share a row.
// `header` is the title of the group a row opens ("" for every other row): the first row of each group draws its group's
// header above itself (cahier des charges section 6.6, docs/design-system.md section 12.8: group headers in Inter 13/600), so
// the row index stays the result index.
// Returns {removed, inserted, moved} (counts, for tests).

function uniqueKeys(keys) {
    const out = [];
    const seen = Object.create(null);
    for (let i = 0; i < keys.length; i++) {
        let k = String(keys[i]);
        if (seen[k] === true)
            k = k + "#" + i;
        seen[k] = true;
        out.push(k);
    }
    return out;
}

// The header of each row: its group's title on the group's first row, "" on the others. groupIds: the group id of each row in
// order; titleOf: group id -> title. A group's rows are consecutive, so a header opens each run of one id.
function headers(groupIds, titleOf) {
    const out = [];
    for (let i = 0; i < groupIds.length; i++)
        out.push(i === 0 || groupIds[i] !== groupIds[i - 1] ? String(titleOf(groupIds[i]) ?? "") : "");
    return out;
}

// Where row `index` ends below the list's top: every row `rowHeight` tall, a row that opens a group (a non-empty header) taller
// by `headerHeight`. -1 for an index outside the rows.
function rowBottom(rowHeaders, index, rowHeight, headerHeight) {
    if (index < 0 || index >= rowHeaders.length)
        return -1;
    let y = 0;
    for (let i = 0; i <= index; i++)
        y += rowHeight + (rowHeaders[i] !== "" ? headerHeight : 0);
    return y;
}

// `rowHeaders` (optional, one per key): the header role of each row ("" when absent).
function sync(model, keys, rowHeaders) {
    const head = i => rowHeaders && rowHeaders[i] !== undefined ? String(rowHeaders[i]) : "";
    const want = uniqueKeys(keys);
    const wanted = Object.create(null);
    for (const k of want)
        wanted[k] = true;
    const stats = {removed: 0, inserted: 0, moved: 0};
    for (let i = model.count - 1; i >= 0; i--) {
        if (wanted[model.get(i).key] !== true) {
            model.remove(i);
            stats.removed++;
        }
    }
    for (let i = 0; i < want.length; i++) {
        if (i < model.count && model.get(i).key === want[i]) {
            if (model.get(i).itemIndex !== i)
                model.setProperty(i, "itemIndex", i);
            if (model.get(i).header !== head(i))
                model.setProperty(i, "header", head(i));
            continue;
        }
        let j = -1;
        for (let m = i + 1; m < model.count; m++) {
            if (model.get(m).key === want[i]) {
                j = m;
                break;
            }
        }
        if (j > i) {
            model.move(j, i, 1);
            model.setProperty(i, "itemIndex", i);
            if (model.get(i).header !== head(i))
                model.setProperty(i, "header", head(i));
            stats.moved++;
        } else {
            model.insert(i, {key: want[i], itemIndex: i, header: head(i)});
            stats.inserted++;
        }
    }
    return stats;
}
