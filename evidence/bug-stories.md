# Bug stories (at least 3 per team)

> Real bugs that **you** hit, with a screenshot of the real error.
> Template below. Delete this note when you have written yours.

## Bug 1: ✏️ title

- **Who / when:** ✏️
- **The error:** ![screenshot](./bug1.png)
- **What we thought it was:** ✏️
- **What it really was:** ✏️
- **The fix:** ✏️ (link to the commit)

## Bug 2: ✏️

## Bug 3: ✏️

---

### Bugs found while the first version was built (use as hints, not as your stories)

These came up while the code was first generated and tested (see AI_LOG.md #1).
They are **not** your bug stories, but you may meet similar ones:

- A straight-line trend over only a few seconds of data predicted memory
  jumping from 2% to 34% in 30 min. Fixed with `BRAIN_MIN_SPAN`: the brain waits
  until its window covers at least 5 minutes.
- The CPU "normal" was computed over the whole history, including the current
  window, so a long stress test became "normal". Fixed by leaving out the last
  `BRAIN_WINDOW` lines (`head -n -N`).
- `ps %cpu` is CPU time divided by the process's lifetime, not "right now", so a
  process must be busy for a while before the guard dog notices it.
