# The Grassfield hills, as a real place

The sources of the Grassfield hills' pictures (ADR-0129). Nothing here runs in the session or in the package's build: what ships is what
`ship.py` writes into `ui/Grassfield/Ui/hills/`, and the shader `ui/Grassfield/Ui/shaders/hills.frag`.

| File | What it makes |
|---|---|
| `terrain.py` | The land: the artwork's four hill lines, carved by simulated water |
| `scene.py` | The land, the grass, the trees and the sky, rendered by Cycles to a multilayer EXR |
| `clouds.py` | The cumulus and the cirrus, marched ray by ray |
| `scene_light.py` | The four hours: where the sun stands, how each picture is developed |
| `develop.py` | The air, the mist, the sun and the stars, the lens and the film: a whole still |
| `plates.py` | The layers the shader puts together |
| `ship.py` | The files the desktop ships, and what it has to know of their light (`ui/Grassfield/Ui/HillsSeen.js`) |
| `denoise.py` | Open Image Denoise, through the library Blender carries |

```sh
python3.13 -m venv venv && venv/bin/pip install -r branding/wallpapers/requirements.txt
cd branding/wallpapers
python terrain.py land.npz                                                   # about a minute
python clouds.py "clouds-{phase}.npz" --width 3072 --phase dawn,day,evening,night
python scene.py land.npz "{phase}.exr" --phase dawn,day,evening,night --width 2560 --samples 24
for p in dawn day evening night; do python plates.py $p.exr clouds-$p.npz out/$p --phase $p --still "stills/$p-{set}.png"; done
python ship.py "stills/{phase}-{set}.png" out ../../ui/Grassfield/Ui/hills ../../ui/Grassfield/Ui/HillsSeen.js
```

Drafts: `scene.py --width 640 --samples 10 --amount 0.35 --mesh 1000` renders an hour in a few seconds; `--border` renders one part at
full scale. Every random choice has a seed: the same command gives the same place. An hour's exposure, air and mist (`LOOKS` in
`scene_light.py`) need no new render: develop again. Where its sun stands (`SUNS`) does.
