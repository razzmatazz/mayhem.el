# Plan: leave hidden pages alone, and use vui's interval timer

## Status

Not started.  Needs a decision on the question under
[Coming back to a page](#coming-back-to-a-page).

## Problem

A page that no window shows still costs as much as one on screen:

- `mayhem-sync--on-change` re-renders every open page that reads a
  changed resource, shown or not.
- A going run's page, and its log page, refetch every
  `mayhem-run-refresh-interval` (10 s) for as long as the buffer lives.
  Bury one and it keeps asking the API, and redrawing, until the run
  ends.

octocat.el had the first problem and fixed it in `b61e712`.

Both timers are also hand-written: `mayhem-use-timer`, and the
`run-with-timer` in `mayhem-run--use-run`.  vui has had
`vui-use-interval` since 2026-11-04, which is older than the 2026-11-10
snapshot mayhem already needs.

## Goals

- A hidden page neither re-renders nor polls.
- Once shown, it is up to date without a key press.
- No repeating timer of our own.

Not goals: polling pages other than a going run's, slowing down while
idle or on battery, or prefetching.  octocat has these; mayhem has shown
no need for them.

## Design

### What counts as shown

A page is shown if `(get-buffer-window buf t)` finds a window, on any
frame.  octocat uses `'visible`, which leaves out minimized frames, but
then needs a global `after-focus-change-function` to notice a frame
being restored.  mayhem has few pages open, so it treats one in a
minimized frame as shown and needs no global hook.

### Rendering

In "Pages" of `mayhem-sync.el`:

- `mayhem-sync--stale`, buffer-local: non-nil if the page missed a
  render while hidden.
- `mayhem-sync--render-page BUF`: re-render now if BUF is shown, else
  set the flag.
- `mayhem-sync--on-change` still bumps each version ref at once, so
  whichever render comes next reads the new data, then calls
  `mayhem-sync--render-page` instead of `vui-rerender`.
- The deferred render in `mayhem-sync--show-notice` goes through it too.

`mayhem-toggle-view` and `mayhem-list--apply` keep `vui-rerender`: they
act on the page the user is in.

### Noticing that a page is shown

`mayhem-page-mode` adds a buffer-local `window-buffer-change-functions`
entry.  Emacs calls a local one only when a window starts showing that
buffer, so other buffers pay nothing.  It runs during redisplay, so it
only schedules the work with `(run-at-time 0 nil ...)`, which checks
that the buffer is still live and shown, clears the flag and renders.

The `add-hook` sits in the mode's body, not at top level, which
melpazoid rules out.

### Coming back to a page

With polling paused, a going run's page can be long out of date when it
is shown again.  The next tick would fix that, up to 10 s later.

**To decide:** should showing a page also call `(mayhem-sync-refresh buf
t)`, which refetches only what is no longer fresh?

- **Yes (recommended).**  Opening a page that is already open does this
  today, so switching to it with `C-x b` or `q` would act the same.
  Costly resources keep their long `:max-age`, so they aren't fetched
  again early.
- **No.**  Only the going run catches up, at its next tick.  Fewer
  requests, but a page reached with `C-x b` may show old data, as now.

### Timers

`mayhem-run--use-run`:

```elisp
(vui-use-interval () (and live mayhem-run-refresh-interval)
  (when (get-buffer-window nil t)
    (mayhem-sync-request spec t)))
```

The timer keeps ticking while the page is hidden, but does nothing.  The
body always sees the latest `spec`; the current effect depends on `live`
alone, so it would keep an old one.

`mayhem-use-unfold`:

```elisp
(vui-use-interval (to) (and moving mayhem-unfold-interval)
  (let ((next (mayhem-unfold-step now from to)))
    (vui-set-state :shown next)
    (when (= next to) :stop)))
```

Two differences from `mayhem-use-timer` to keep in mind:

- It stops on `:stop`, not on nil.
- `now` comes from the last render.  A tick that beats the render of the
  one before repeats a step.  At 25 ms a frame that should be rare, and
  only slows the fold by a frame.

`vui-use-interval` signals for an interval that isn't a positive number
or nil, so check what `mayhem-run-refresh-interval` set to 0 should do;
today it makes a timer that fires only once.

## Steps

Each leaves `make ci-all` passing, and can be a commit of its own.

1. **Timers.**  Switch both to `vui-use-interval` and delete
   `mayhem-use-timer`.  Nothing changes for users.
2. **Rendering.**  Add the stale flag, `mayhem-sync--render-page` and
   the mode's hook.
3. **Polling.**  Skip a hidden run page's ticks, and refresh on showing
   if so decided.
4. **Docs.**
   - `docs/using-vui.md`: re-render through `mayhem-sync--render-page`;
     replace the timer advice with `vui-use-interval`; drop the warning
     about `vui-mount` from a handler, and check the one about
     `vui-collapsible`.
   - `docs/mayhem-sync.md`, `docs/usage.md`: a going run refetches only
     while shown.
   - `AGENTS.md`: drop the remount recipe if `vui-rerender` also covers
     a component whose props or state changed.  So far only a changed
     render body has been checked, and that works.
   - `CHANGELOG.md`: a line for steps 2 and 3.

## Tests

In `test/mayhem-sync-tests.el`, with a small component reading a
made-up resource, and `vui-render-delay` nil:

- A change to a hidden page renders nothing and sets the flag; showing
  the page renders once, with the new data, and clears it.
- A change to a page on screen renders at once.
- Several changes while hidden give one render.
- Killing a stale page before its scheduled render signals nothing.
- A going run's tick requests nothing while hidden, and does once shown.

Batch Emacs doesn't redisplay, so the tests call the hook's function
themselves, and check that the mode installed it.

By hand, in the user's Emacs: folds still ease open and closed; bury a
going run's page, wait, and see in `mayhem-doctor` that its fetch time
stands still; show it again and see it catch up.

## Risks

- **`make screenshots`.**  octocat's version of this broke its
  harness, which drew pages out of sight; `2556fae` fixed it.  Run it
  after step 2: no `.txt` file should change.
- **A page that stays stale.**  If the hook doesn't fire, a page shows
  old data until its next change.  Check switching tabs, restoring a
  window configuration, and a new frame.  `g` always refetches, but
  unchanged data doesn't redraw, so it would not repair such a page.

## Afterwards

Separate work, in this order:

1. Fit pages in narrow windows (octocat `e95f1a4`): at 50 columns, run
   lists take 96, defect lists 89, and headings and the trend's tab row
   overflow.
2. Fetch CI's dependencies only when they may have changed (`b43652e`).
3. Drop resources from the store that weren't fetched for 30 days, and
   the files only they name.
4. Count and time renders in `mayhem-doctor` (`3ad197f`).
5. See whether `mayhem-trend-view` still needs its workaround for vui
   wiping the buffer; it could not be reproduced on 2026-12-29.
