import QtQuick

// apps/messages/src/rowmodel.h: rows with one role, `row`.
ListModel {
    id: root

    dynamicRoles: true

    function at(index: int): var {
        return index >= 0 && index < root.count ? root.get(index).row : {};
    }
    function indexOf(key: string): int {
        for (let i = 0; i < root.count; i++) {
            if (root.get(i).row.key === key)
                return i;
        }
        return -1;
    }
    function change(index: int, row: var): void {
        root.setProperty(index, "row", row);
    }
    function set(rows: var): void {
        root.clear();
        for (const row of rows)
            root.append({row: row});
    }
}
