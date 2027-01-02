---
id: core-005
title: Package a standalone Mac app
agent: claude
risk: medium
grill: completed
verification:
  - game/tests/run.sh
---

# Grill Gate

- May the Godot 4.8 export templates be downloaded? Yes, approved by Rade on 2027-01-02.
- Should the app be signed and notarized? Not now. This Mac has no Apple signing identity, so the app is signed ad hoc and macOS warns when it is opened on another Mac.

# Context

The game runs through the Godot editor binary. People without Godot cannot play it yet.

# Acceptance Criteria

- Core.app opens on a Mac that does not have Godot.
- A full world can be finished in the packaged app.

# Constraints

- Do not commit build output.

# Review Notes

- Test on a fresh user account.

# Result

- `game/export_presets.cfg` builds a universal app (Apple silicon and Intel) without the tests. The signature check passes.
- The release app opened to the title screen with no Godot on its PATH and an empty save folder.
- Official export templates ignore `--script`, so the bot cannot drive Core.app itself. A temporary copy of the project with the bot built in was exported with the same release template, and finished four worlds without a window. The bot also finished one world using the game data from inside Core.app, run by the Godot editor binary.
- Not done: opening it on another Mac or a fresh user account, running it on an Intel Mac, and a person finishing a world in it.
