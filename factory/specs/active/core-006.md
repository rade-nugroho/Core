---
id: core-006
title: Polish the 3D
agent: claude
risk: medium
grill: completed
verification:
  - game/tests/run.sh
---

# Grill Gate

- Owner: Rade. Asked in chat to polish the 3D, then listed: wireframe overlay, linear blend skinning, two-bone IK for the feet, UV checker, tangent space normals, GGX roughness, facial blend shapes, three-point lighting, PCF shadow mapping, depth of field, ray tracing.
- Assumption: wireframe and UV checker are inspection tools, so they are in a studio on the title screen and not in the game.
- Out of scope: outside models, textures, or voices.

# Acceptance Criteria

- Every item on the list can be seen in the game or in the studio.
- All tests pass and the game stays above 60 fps in full screen on the Mac it was built on.

# Constraints

- The street layout does not change.

# Review Notes

- Look at faces up close, coats while walking, and puddles at street corners.

# Result

- Measured on an Apple M5, GPU time per frame: about 7 ms at 1280x720 and 11.5 ms in a 3024x1718 window with the default 1080-line limit. At a full 2560x1440 it is about 17 ms, up from 11 ms before the polish.
- Found and fixed while measuring: joining meshes through the GPU made loading take 34 seconds. It now takes about 0.6 seconds.
- Found and fixed by the bots: walking almost straight into a corner could stop the player.
- Fixed in passing: the red dot sat below the point where bullets go. It is now centered.
- Hardware ray tracing is not available in Godot 4.8 on macOS. Reflections of buildings are traced in the street shader instead.
