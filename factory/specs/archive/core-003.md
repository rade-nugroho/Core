---
id: core-003
title: Fix what an independent review finds
agent: claude
risk: medium
grill: completed
verification:
  - game/tests/run.sh
---

# Grill Gate

- Owner: Rade. CLAUDE.md forbids mock, stub, and slop code.
- Out of scope: style preferences with no effect on players or maintainers.
- Review failure: a confirmed bug is left without a fix or a written reason.

# Context

The author should not be the only reader of this code.

# Acceptance Criteria

- A reviewer on a different model reads every script.
- Each finding is fixed, or dismissed here with a reason.
- Each fixed bug that can be tested has a test.

# Constraints

- No rewrites of working code.

# Review Notes

- Compare the findings with the diff.

# Result

Built and verified on 2 January 2027. Waiting for acceptance. Reviewed by Claude Sonnet, which traced 11 findings. All were fixed.

1. A stray enemy bullet could make a story choice. Tested.
2. Background sound stacked after each return to the title. Tested.
3. The player could act behind the opening cards. Tested.
4. A crash or full disk could lose a save. Saves now go to a second file first, and failures are shown. The failure message is tested. A crash during a write was not reproduced.
5. Late decisions in the trace could not be reached. It now scrolls to the newest one.
6. Resuming the finale started next to Hollowed. It now uses a safe corner.
7. Valid JSON with wrong contents could leave a black screen. Tested.
8. A saved run did not record which world it belonged to. It now does.
9. Hollowed tracked the player through walls. They now need sight or sound.
10. Old magazines and bleeding carried over or vanished between saves.
11. Unused code was removed.
