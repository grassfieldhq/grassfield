.pragma library

// The words a document opens on when José cites a passage of it (docs/specs/jose.md section 10), as a person would type them in the search field: the first ones of the passage. A line that ends, a word cut in
// two or a letter that the file writes in its own way can hide a long run of them, so fewer are tried until they are found.
const LENGTHS = [10, 6, 4, 2];

function tries(text) {
    const words = String(text).split(/\s+/).filter(w => w !== "");
    const out = [];
    for (const n of LENGTHS) {
        const some = words.slice(0, n).join(" ");
        if (some.length > 5 && !out.includes(some))
            out.push(some);
    }
    return out;
}
