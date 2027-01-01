.pragma library

// The colours of José's headscarf (owner decision Q-194, ADR-0127 D-10; docs/design-system.md section 12.30): the files of branding/jose/build.py and the values of `jose.scarf`. Pink is hers.
const NAMES = ["pink", "coral", "gold", "green", "blue", "violet"];

function worn(name) {
    return NAMES.indexOf(name) >= 0 ? name : NAMES[0];
}

// Its name, in the person's language.
function title(name) {
    return {
        pink: qsTranslate("Scarves", "Pink"),
        coral: qsTranslate("Scarves", "Coral"),
        gold: qsTranslate("Scarves", "Gold"),
        green: qsTranslate("Scarves", "Green"),
        blue: qsTranslate("Scarves", "Blue"),
        violet: qsTranslate("Scarves", "Violet")
    }[worn(name)];
}

// Its colour: a token, which the drawing takes too.
function color(name, tokens) {
    const n = worn(name);
    return tokens["joseScarf" + n.charAt(0).toUpperCase() + n.slice(1)];
}
