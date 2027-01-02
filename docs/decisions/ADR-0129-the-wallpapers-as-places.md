# ADR-0129: The Grassfield wallpapers as real places

Status: Accepted for the Grassfield hills (owner, 2027-01-02, Q-196: by default everywhere, in 1.0.0-rc26); the other three artworks wait (section "Decision", 6) · Date: 2027-01-02 · Decider: owner ·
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

## Decision

1. **The same picture, real.** The composition stays the artwork's: its four hill lines (`HILL_X`, `HILL_KNOTS`, `HILLS`) are the crests of a land carved by simulated water, its sun and its moon
   stand where the artwork's do (by day, beside the picture), its hours keep the hues of their palettes.
2. **Everything is made here** (`branding/wallpapers/`): the land, the grass blade by blade, the gallery forests, the clouds, the stars. No photograph, no model and no texture from elsewhere.
   Blender's renderer (the Python module `bpy`) is a tool of the drawing, as FontForge is for the typeface: it is no dependency of the session or of the package's build.
3. **Layers** (`plates.py`): the land and its coverage, the bare sky, the clouds on a band wider than the picture, the mist's colour, and the distance of every pixel.
4. **One fragment shader** (`ui/Grassfield/Ui/shaders/hills.frag`) moves three things, each by that distance: the clouds slide, the mist flows between the hills, the near grass bends; by day the clouds' shadows cross the land.
   The dark appearance is the same hour with less of its light, from the same layers.
5. **The rules of motion do not change**: still on the desktop, moving on the lock screen and in the saver, never every frame, still with Reduce Motion, on battery and with the displays off.
6. **The other three follow**, in this order: Meadow, Ridgeline, Field Rows. Not before the 1.0 (Q-163): nobody asked for them in rc26.

## How it is in the session (Q-196)

- **A still, and layers for the movement.** What a screen shows at rest is one picture (`ui/Grassfield/Ui/hills/<hour>-<set>.webp`, 2560 x 1440; 640 x 360 for a tile), cut at the sky and never at the land. The
  layers (the hour's four, and the distance and the grain they share) are read only while the picture moves or rests where the lock left it: on the lock with "Moving clouds", and in the "Clouds" saver.
- **Read at once, not aside.** A screen's first frame has its hills. The lock reads its own ahead, as it does a photograph (`LockStill.qml`); a surface that comes while that read runs shows its ground until it ends.
- **Measured once.** `ship.py` writes the luminance of each picture beside it (`HillsSeen.js`), the clouds taken at 48 places of their way round; the desktop, the menu bar and the Mist read that, as they read a
  photograph's statistics. `tests/unit/tst_hills.qml` holds the numbers to the pixels.
- **The drawing stays** for a file that cannot be read, for a slot that is not on screen, and for the other uses of its hills (empty states, José's panel).
- **`wallpaper.movingFrameMs` is 50** (100 before): ten steps a second showed the grass as jerks.
- **The grounds do not change**: the boot screen, the login screen's compositor and the exit cover keep `session.ground`, the drawing's.

## What the integration had to settle

- **Security (R12).** The lock and the login screen draw `GrassfieldArtwork`, so they now decode the package's WebP and PNG files and run one more shader. `tests/security/lock_palette.py` allows the new types for that one
  file. The review, by an agent that wrote none of it, found no way to the lock or to a file of somebody's choosing; its record is in
  `docs/release/1.0.0-rc26-notes.md`.
- **The bar's tone and the Mist.** From the measure above. Gate A2 holds on the eight pictures without the frosted band on 16:9, 16:10 and upright screens, clouds anywhere; a 21:9 or 32:9 screen cuts the sky down to the
  clouds and gets the band in some hours, as it does over a photograph. The dark Day and Evening were developed darker for that.
- **Weight.** 6.0 MB in the repository and in the package, beside the code that reads them.
- **P1, P3, P5 and the battery.** Not measured on the reference machine: the owner chose to release the candidate first (Q-196). Each screen holds its picture, 8 to 15 MB in the shell and as much in the lock's process.
- **Gate D1b.** A realistic landscape is also what other systems show by default. The picture has to read as the Grassfields (rounded grass hills, gallery forests, mist in the valleys), and the recognition test is run with it.
- **No new feature before the 1.0 (Q-163).** The owner made the exception (Q-196).

## Verified, and not

- Verified on 2027-01-02, in an Arch container with the project's pinned Qt 6.12.1, OpenGL drawn by the processor: the sixteen stills load at their sizes; the moving layers start as the still (1 to 6 of 255 apart on average
  over the eight pictures, the edges of the clouds most; the still fades over them for 1 s); the clouds move; the measures hold the pixels; A2 as above.
- Found on the way: a sampler named `noise` is never bound by Qt (GLSL has functions of that name, `qsb` writes `_noise`), so the mist read whatever texture came last. It is `grain`, and a test holds the names.
- Not verified: the look on a real screen, at 1.25 and on 4K (the picture is 2560 wide, so a little soft there); the shader's cost on a real graphics processor; P1, P3, P5, memory and the battery on the reference machine.
