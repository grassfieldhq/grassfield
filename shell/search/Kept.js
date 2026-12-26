.pragma library

// The commands a person keeps (ADR-0094 D-13; docs/specs/keep.md): the row shown while they name one. Pure.

const MAX_NAME = 80;

// The name as it is kept: one line, single spaces, cut to MAX_NAME; "" when nothing is typed.
function cleanName(text) {
    return String(text).replace(/[\u0000-\u001f\u007f-\u009f\u061c\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]+/g, " ").replace(/\s+/g, " ").trim().slice(0, MAX_NAME).trim();
}

// What Return does with the typed name. `naming`: {id ("" for a new command)}, `kept`: the commands there are [{id, name}].
//   {does: "none"}               nothing typed;
//   {does: "keep", name}         a new command;
//   {does: "replace", name, id}  a new list under the name of a command that is there: that command changes;
//   {does: "rename", name, id}   another name for the command `naming.id`;
//   {does: "taken", name}        that name is another command's.
function verdict(text, naming, kept) {
    const name = cleanName(text);
    if (name === "")
        return {does: "none"};
    const same = kept.find(k => k.id !== naming.id && k.name.toLowerCase() === name.toLowerCase());
    if (naming.id !== "")
        return same !== undefined ? {does: "taken", name: name} : {does: "rename", name: name, id: naming.id};
    return same !== undefined ? {does: "replace", name: name, id: same.id} : {does: "keep", name: name};
}

// A name to start from: what stands before a colon in what the person typed ("work mode: dark, …"), else what the list does.
function suggestion(typed, titles) {
    const colon = String(typed).indexOf(":");
    const head = colon > 0 ? cleanName(String(typed).slice(0, colon)) : "";
    return head !== "" ? head : cleanName(titles.join(", "));
}
