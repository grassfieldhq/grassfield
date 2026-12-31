# Grassfield Glyphs: the sources

The symbols of Grassfield (ADR-0122, `docs/design-system.md` section 10). Each is a short line of text: centre lines on a grid of 24
units, which `build.py` turns into outlines with the stroke and the opening ends of Grassfield Sans.

| Path | What it is |
|---|---|
| `drawings/symbols.txt` | every symbol, one per line; the notation is described at the top of `sym.py` |
| `drawings/bold.txt` | the symbols that have fewer details in the bold weight |
| `drawings/small.txt` | those that have fewer details at 16 px, in the regular weight |
| `drawings/frame.txt` | how much a drawing grows and moves to look as large as the others |
| `names.txt` | the files of the interface and the symbol each one shows |
| `eng.py`, `sym.py`, `draw.py`, `letter.py` | the stroke, the notation, the outlines, the letters (taken from Grassfield Sans) |
| `build.py`, `requirements.txt` | writes the files that `names.txt` lists, at 24, 20 and 16 px |
| `check.py` | the size, the place and the white gaps of the drawings |
| `glyphs.sha256` | the record of the shipped files, checked by `tests/ci/icon_glyphs.py`; that they come from the drawings is what `build.py --check` says, in some seconds |

## Adding or changing a symbol

1. `python3 -m venv DIR && DIR/bin/pip install --require-hashes --only-binary :all: -r branding/glyphs/requirements.txt`
2. Write the line in `drawings/symbols.txt`, and the file that the interface asks for in `names.txt`. The set has symbols that no
   screen uses yet: look there first.
3. `DIR/bin/python branding/glyphs/check.py NAME`, then `DIR/bin/python branding/glyphs/build.py`.
4. Look at it at 16, 20 and 24 px, light and dark, beside its neighbours.

## Licence

CC-BY-SA-4.0, like the rest of Grassfield's art (`branding/LICENSES.md`). Every symbol was drawn for Grassfield; none is traced from
another set. The Bluetooth sign belongs to its owner and names that technology only.
