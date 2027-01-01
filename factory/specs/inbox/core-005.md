---
id: core-005
title: Package a standalone Mac app
agent: claude
risk: medium
grill: required
verification:
  - game/tests/run.sh
---

# Grill Gate

- Open question for Rade: may the Godot 4.8 export templates be downloaded? The standalone app needs them, and they are a large official download.
- Open question for Rade: should the app be signed and notarized? That needs a paid Apple developer account. Without it, macOS warns on first launch.

# Context

The game runs through the Godot editor binary. People without Godot cannot play it yet.

# Acceptance Criteria

- Core.app opens on a Mac that does not have Godot.
- A full world can be finished in the packaged app.

# Constraints

- Do not commit build output.

# Review Notes

- Test on a fresh user account.
