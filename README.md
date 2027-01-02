# Core

A first-person story shooter set in Oskarn, a sealed district that falls apart over six decisions. The in-game text is in Indonesian.

You play Dren Vask, hired to hunt a masked hacker called Core. Hours keep going missing from your memory. Warden, a voice in your implant, offers to hold the gun for you.

Every choice grows its own tree of consequences, and each finished world changes the next one. The full background is in [docs/lore.md](docs/lore.md), which contains spoilers.

## Play

You need [Godot 4.8](https://godotengine.org/). On a Mac with Homebrew:

```sh
brew install --cask godot
```

Then, from this folder:

```sh
godot --path game
```

There are no mission markers. A message names a place and a direction. Use the compass and the neon towers to find it.

| Key | Action |
|---|---|
| W A S D | Move |
| Shift | Sprint |
| C | Crouch, harder to see |
| Space | Jump |
| Left mouse | Fire, or strike when the magazine is empty |
| Right mouse | Aim |
| R | Reload |
| H | Bandage |
| E, hold | Use, talk, or choose |
| Q, hold | Scan with the implant |
| F | Let Warden help |
| Tab, hold | See your decisions and what they caused |
| Esc | Pause |

Progress is saved after every decision. A choice cannot be undone.

## 3D studio

Choose Studio 3D on the title screen to look at the characters, the rifle, and the vehicles. It can show a wireframe overlay, a UV checker, the normal map, and roughness. It also has switches for each of the three lights, soft shadows, depth of field, foot IK, and the bones, and sliders for expressions and face shapes.

## Rebuild the characters

Heads, hair, and clothes are made by scripts, and the results are in `game/models`. Clothes are folded by a cloth simulation. You only need this to change them. It needs [Blender](https://www.blender.org/) 5.2:

```sh
tools/models/build.sh
```

The fabric patterns come from `python3 tools/models/fabrics.py game/textures/fabrics.png`, which needs numpy and Pillow.

## Build the Mac app

Install the macOS export templates for your Godot version (Editor > Manage Export Templates), then:

```sh
mkdir -p game/build
godot --headless --path game --export-release macOS build/Core.app
```

The app is in `game/build/Core.app` and runs without Godot. It shares its saves with the version you run from source.

It is not notarized by Apple. On another Mac, the first launch is blocked. Allow it in System Settings > Privacy & Security > Open Anyway.

## Test

```sh
game/tests/run.sh
```

This runs the story rules, saving and resuming, the character rig, the studio, and four bots that each finish a whole world through the real controls. Add a number to play more worlds, for example `game/tests/run.sh 12`. Tests use temporary save folders, so they do not touch your saves.

## Layout

| Path | Contents |
|---|---|
| `game/main.gd` | Game flow, saving, and how story facts change the world |
| `game/story/` | Story engine and all story text |
| `game/world/` | District, story locations, bullets, usable objects, mesh builder, shaders |
| `game/actors/` | Player, enemies, and civilians |
| `game/studio.gd` | The 3D studio |
| `game/ui/` | Screen text and menus |
| `game/sfx.gd` | Every sound, synthesized at startup |
| `tools/models/` | Scripts that make the characters in Blender |
| `factory/specs/` | Work queue: `inbox` is waiting, `active` is built and waiting for acceptance |

## Known limits

- The world is one district, not a full city.
- Every model and texture is made by scripts in this repository. There are no scanned people, motion capture, or recorded voices.
- Ray tracing covers the reflections of buildings in wet streets. It runs in a shader, because Godot 4.8 does not support hardware ray tracing on macOS. People, cars, and signs are reflected only while they are on screen.
- On large windows the 3D picture is drawn with at most 1080 lines and enlarged. Settings has a full resolution switch.
- Keyboard and mouse only.
- Tested on one Mac with an Apple M5.
- Two reactions in the same world can still contradict each other. Tests do not catch that.
- The Mac app is not notarized and has only been opened on the Mac that built it.
