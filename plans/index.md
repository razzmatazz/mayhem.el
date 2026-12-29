# Plans

What is planned for mayhem.el, and how far each plan is.  Add a row when
an idea comes up, link its plan once one is written, and update the
status in the commit that changes it.

Status is one of: idea (no plan yet), planned, in progress, done,
dropped.

| Plan | Status | Updated | What it does |
|---|---|---|---|
| [Hidden pages](hidden-pages.md) | done | 2026-12-29 | Pages redraw and refetch only while a window shows them |
| [Backtrace source links](backtrace-source-links.md) | in progress | 2026-12-29 | A backtrace's files link to their line in the repository |
| Narrow windows | idea | 2026-12-29 | Fit pages at 50 columns: run lists take 96, defect lists 89, and headings and the trend's tab row overflow.  As octocat.el's `e95f1a4` |
| CI dependencies | done | 2026-12-29 | `make ci` fetches them only when they may have changed, or a day passed, as MELPA limits requests.  As octocat.el's `b43652e`; no plan was written |
| Store pruning | done | 2026-12-29 | Drop resources not fetched for 30 days, and the files only they brought.  No plan was written; see "Pruning" in [mayhem-sync.md](../docs/mayhem-sync.md) |
| Render timings | idea | 2026-12-29 | Count and time each page's renders in `mayhem-doctor`.  As octocat.el's `3ad197f` |
| Trend workaround | idea | 2026-12-29 | See if `mayhem-trend-view` still needs its workaround for vui wiping the buffer, which could not be reproduced |

The ideas are in the order suggested for doing them.
