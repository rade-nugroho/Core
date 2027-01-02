---
id: core-001
title: Make the finale impossible to get stuck in
agent: claude
risk: medium
grill: completed
verification:
  - game/tests/run.sh
---

# Grill Gate

- Owner: Rade. Decided in chat: finish the game end to end.
- Out of scope: new story content.
- Review failure: a route fails, or the limits that catch stuck runs are loosened.
- Riskiest assumption: the cause is in the game and not only in the bot.

# Context

One of four bot routes stood still in the finale for 420 seconds and never reached an ending.

# Acceptance Criteria

- The cause is written down here.
- All four routes finish a world.
- Twelve more seeds finish a world.

# Constraints

- Do not raise the time or death limits in the bot.

# Review Notes

- Check whether a human could hit the same problem.

# Result

Built and verified on 2 January 2027. Waiting for acceptance.

- Cause: the magazine was empty and the bot held R. The game reloads on a fresh press, so it never reloaded. A bystander in the line of fire caused a second kind of stop, because Dren lowers the rifle. A person would press again or step aside, so both fixes are in the bot.
- A guess about tight corners was tried first. It did not help and was reverted.
- Earlier, the bots also found a real trap: going down near enemies with no ammunition repeated forever. Warden now clears the nearest two, and the player wakes at a safe corner with two magazines.
- Result: 4 routes and 24 more worlds all finished. Limits were not changed.
