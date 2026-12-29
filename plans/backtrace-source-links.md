# Plan: link a backtrace's files to the repository

## Status

In progress: step 1 is done, 2 and 3 are open.  Looking files up in
GitHub was built, then dropped: see "Dropped".

## Problem

A crash's backtrace names a source file and line for many frames, and
its run often names a repository and commit, but the page showed the
first as plain text.  Two things stand in the way:

- Mayhem gives a file's path where it was *built*, not in the
  repository.
- A code defect has no `last_seen_run_number`, so its page never fetched
  the run, and so the commit.  Its example test case names its run.

What real defects showed, on 2026-12-29:

| Built as | In the repository | Told by |
|---|---|---|
| `/src/haproxy/./src/haproxy.c` | `src/haproxy.c` | the directory's name |
| `github.com/hashicorp/terraform/main.go` | `main.go`, of a fork | the directory's name |
| `/src/haproxy/fuzz_cfg_parser.c` | `mayhem/fuzz_cfg_parser.c`, copied by the build | nothing; its link is not found |
| `/app/src/gps_uploader.c` | `car/src/gps_uploader.c` | nothing; no link |
| `./malloc/malloc.c`, `/src/llvm-project/...` | not there | |

## Goals

- A frame of the target's own code links to its line, at the commit of
  the run that crashed.
- No link where the path does not tell.
- Self-contained: no package, program or service but Mayhem's.

Not goals: libraries' sources (glibc, LLVM, a Go module), or a checkout
on disk.

## Design

- **The commit** is the example test case's run's, fetched with the
  defect's evidence unless the page fetches that run anyway.  A test
  case's page has its run already.
- **The file** is what follows the directory named as the repository
  (`mayhem--repo-file`).  A path without one stays plain.

## Known limits

- A run may name another commit than its image was built from, such as
  an image tagged `master`.  Lines are then off, and nothing in the API
  tells.
- A file the build moved within the checkout leads to a page not found.
- A file the build edited or generated can differ from the repository's.
- The run's commit must have been pushed.

## Checked

On 2026-12-29, against the crashes of up to four code defects a target
in every project one account sees: 135 crashes, 35 of them of a run
naming a repository.  They gave 47 distinct links:

- 19 open the file, at a line that fits the crash, by the path alone.
- 21 more did with the list of files, since dropped; they are plain now,
  or not found.
- 7 lead to a page not found.  All are of one repository that is gone or
  private.

Frames left plain were libraries' or generated files.  Most crashes, 100
of 135, name no repository, and nothing here can link those.

## Steps

1. Links by path, on GitHub, GitLab and Bitbucket.  Done.
2. The same for an API defect's stack trace, whose frames also have a
   path and line, but are kept as text.
3. Fill a code defect's empty Run and Source fields from its example's
   run.

## Dropped: asking GitHub where a file is

GitHub's API gives all the files at a commit in one request, and the
path ending most alike finds a file the build moved.  It was built and
worked, for 21 of the 47 links above, but made mayhem.el depend on a
second service, with a token of its own for private repositories and a
limit of 60 requests an hour without.  Dropped to keep the package
self-contained.
