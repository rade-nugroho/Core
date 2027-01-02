---
id: core-002
title: Polish combat, sound, and readability
agent: claude
risk: medium
grill: completed
verification:
  - game/tests/run.sh
---

# Grill Gate

- Owner: Rade. Decided in chat: realistic military sim, one or two hits kill, nearly empty screen, no minimap.
- Out of scope: multiplayer, new weapons, a larger map.
- Review failure: a polish item weakens the realism rules above.

# Context

The first playable build runs at 120 fps on an Apple M5. Fights and consequences need clearer feedback.

# Acceptance Criteria

- The player can tell which direction a hit came from.
- Fallen enemies visibly leave a magazine to pick up.
- Marked enemies show through walls while scanning.
- The trace screen, pause menu, settings, and controls are readable at 1280x720.
- Frame rate stays at or above 60 fps during a fight.

# Constraints

- No external art or audio files.

# Review Notes

- Look at the screenshots, not only the test output.

# Result

Built and verified on 2 January 2027. Waiting for acceptance.

- A red mark points toward whoever hit the player.
- Fallen soldiers leave a green magazine. Hollowed do not carry any.
- Scanning, the trace, pause, settings, and controls were checked in screenshots at 1280x720.
- 120 fps during a fight on an Apple M5.
