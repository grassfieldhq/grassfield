# ADR-0129: The Grassfield wallpapers as real places

Status: Proposed (asked by the owner on 2027-01-02: list the animated wallpapers, then take their realism as far as it goes, "as if they were real pictures"; the
look of the first scene waits for the owner's word, and nothing in the session uses it yet) · Date: 2027-01-02 · Decider: owner ·
Related: ADR-0016 (wallpapers), ADR-0040 (ID-1, IQ-W1, IQ-W3, steps 2, 4a and 9), ADR-0075 (the Mist follows the hour), ADR-0006 (gates), ADR-0109 (D1c)

## Context

What the system draws today (`ui/Grassfield/Ui/GrassfieldArtwork.qml`, `Artwork.js`, the `artwork.*` tokens):

| Artwork | Variants | Moves | Where |
|---|---|---|---|
| Grassfield (sky, sun, four hills) | 8: Dawn, Day, Evening, Night, each light and dark | Four clouds and the sun's light, `wallpaper.moving` (off by default): on the lock screen, and in the "Clouds" screen saver; the desktop holds them still (P1, 2026-11-01) | The default wallpaper; the lock, the login screen, the savers, the Overview, Settings |
| Meadow | 2: light, dark | No | The wallpaper, when chosen |
| Field Rows | 2: light, dark | No | The wallpaper, when chosen |
| Ridgeline | 2: light, dark | No | The wallpaper, when chosen |

Every one is flat shapes in one colour each. The photographs of step 2c and a person's own videos are real pictures already and are not concerned.

Ways looked at for the Grassfield hills:

| Way | Why not, or why |
|---|---|
| Richer shapes and gradients in QML | Still a drawing: no light, no matter, no distance |
| The place computed live by a shader | A real one costs a graphics processor all its time; P1 and the battery forbid it |
| A video | IQ-W3 A: no video ships; a codec, a weight for each hour, a loop that shows, one direction of wind for ever |
| Photographs | They exist beside the artworks; they cannot be the same place at four hours, nor move |
| **The place rendered once, in layers, put together and moved by a small shader** | The light is computed where time does not count; what runs in the session is texture reads |

## Decision (proposed)

1. **The same picture, real.** The composition stays the artwork's: its four hill lines (`HILL_X`, `HILL_KNOTS`, `HILLS`) are the crests of a land carved by simulated water, its sun and its moon
   stand where the artwork's do (by day, beside the picture), its hours keep the hues of their palettes.
2. **Everything is made here** (`branding/wallpapers/`): the land, the grass blade by blade, the gallery forests, the clouds, the stars. No photograph, no model and no texture from elsewhere.
   Blender's renderer (the Python module `bpy`) is a tool of the drawing, as FontForge is for the typeface: it is no dependency of the session or of the package's build.
3. **Layers** (`plates.py`): the land and its coverage, the bare sky, the clouds on a band wider than the picture, the mist's colour, and the distance of every pixel.
4. **One fragment shader** (`scene.frag`) moves three things, each by that distance: the clouds slide, the mist flows between the hills, the near grass bends; by day the clouds' shadows cross the land.
   The dark appearance is the same hour with less of its light, from the same layers.
5. **The rules of motion do not change**: still on the desktop, moving on the lock screen and in the saver, never every frame, still with Reduce Motion, on battery and with the displays off.
6. **The other three follow** once the first is accepted, in this order: Meadow, Ridgeline, Field Rows.

## What the integration has to settle

- **Security (R12).** The lock and the login screen draw `GrassfieldArtwork`. New types there (`Image`, `ShaderEffect`) change what `tests/security/lock_palette.py` allows: a dedicated review first. The
  drawn artwork stays as the picture shown when a layer does not load.
- **The bar's tone and the Mist.** `hillGrid`, `tone` and `ground` read the palette's geometry: they have to come from the layers, computed when these are written. Gate A2 is then measured again for each hour.
- **Weight.** Four hours of layers, and where they live: in the repository, or fetched at the package's build as the photographs are.
- **P1, P3 and the battery**, measured on the reference machine with the scene moving and still.
- **Gate D1b.** A realistic landscape is also what other systems show by default. The picture has to read as the Grassfields (rounded grass hills, gallery forests, mist in the valleys), and the recognition test is run with it.
- **No new feature before the 1.0 (Q-163).** This replaces a drawing that exists; whether it goes in before or after the 1.0 is the owner's to say, and is written in the cahier § 13 then.

## Verified, and not

- Verified on 2027-01-02: the shader, with Qt's own header in place of the browser's, goes through `qsb --qt6` and draws in a `ShaderEffect` (Qt Quick 6.12.1, OpenGL drawn by the processor); the
  picture is the one the browser shows (WebGL 2).
- Not verified: nothing of this ran in a Grassfield session or under Quickshell. The shader's cost on a real graphics processor is not measured, and neither are P1, P3 and the battery.
