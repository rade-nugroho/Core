---
id: core-007
title: Make faces and clothes more realistic
agent: claude
risk: medium
grill: completed
verification:
  - game/tests/run.sh
---

# Grill Gate

- Owner: Rade. Asked in chat for more realistic faces and clothes, and sent links to Poliigon and Mixamo.
- Poliigon and Mixamo both need Rade to sign in. Poliigon does not allow its textures in a shared source project, and this repository is public.
- Out of scope: outside assets, until Rade decides how to use them.

# Acceptance Criteria

- Faces have eyelids, ears, lips, hair, and skin that read as human up close, and no two people look the same.
- Clothes have folds, seams, pockets, and fabric.
- The frame rate stays where it was.

# Constraints

- The rig, the poses, and the game rules do not change.

# Review Notes

- Open Studio 3D and turn on the face close-up.

# Result

- The head is sculpted as a solid in `tools/models/head.py`. It has four expressions and five face shapes, mixed at random for each person.
- Clothes are simulated as cloth in Blender by `tools/models/outfits.py`.
- GPU time in a 3024x1718 window on an Apple M5 is 14.6 ms, the same as before in the same test. With twelve people close by it is 15.7 ms, up from 15.2 ms.
- Still weak: hair looks like thick locks up close, fingers do not move, and walking is animated by code and not from motion capture.
