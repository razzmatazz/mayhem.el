# Plan: link a backtrace's files to the repository

## Status

In progress: steps 1 and 2 are done, 3 and 4 are open.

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
| `/src/haproxy/fuzz_cfg_parser.c` | `mayhem/fuzz_cfg_parser.c`, copied by the build | the list of files |
| `/app/src/gps_uploader.c` | `car/src/gps_uploader.c` | the list of files |
| `./malloc/malloc.c`, `/src/llvm-project/...` | not there | |

## Goals

- A frame of the target's own code links to its line, at the commit of
  the run that crashed.
- No link rather than a wrong one.
- The page never waits for GitHub, and works without it.

Not goals: libraries' sources (glibc, LLVM, a Go module), or a checkout
on disk.

## Design

- **The commit** is the example test case's run's, fetched with the
  defect's evidence.  A test case's page has its run already.
- **Without a list of files**, a path is split after the directory named
  as the repository (`mayhem--repo-file`).
- **On GitHub**, one request gives all the files at a commit.
  `mayhem--find-repo-file` takes the path ending most alike: none if two
  are as alike, or if only the name is, unless the file was in the
  repository's checkout.  Paths known to be libraries' are left out.
- **The `repo-files` resource** keeps only where the backtrace's files
  were found, not the list, and for good, as a commit doesn't change.
  Its component redraws the links once it lands; if it fails, those told
  by the path stay.
- **Tokens**: Mayhem's is sent only to Mayhem.  GitHub's is
  `mayhem-github-token`, nil by default; nothing is read from `gh` or
  auth-source unasked.

## Known limits

- A run may name another commit than its image was built from, such as
  an image tagged `master`.  Lines are then off, and nothing in the API
  tells.
- A file the build edited or generated can differ from the repository's.
- A repository with too many files (about 100,000) is listed only in
  part, so it is treated as not listed.
- The run's commit must have been pushed.

## Checked

On 2026-12-29, against the crashes of up to four code defects a target
in every project one account sees: 135 crashes, 35 of them of a run
naming a repository.  They gave 47 distinct links:

- 40 open the file, at a line that fits the crash: mostly the call of
  the next frame's function.  21 of them needed the list of files.
- 7 lead to a page not found.  All are of one repository that is gone or
  private, whose list GitHub refuses, so the path was all there was.

Frames left plain were libraries' or generated files.  Most crashes, 100
of 135, name no repository, and nothing here can link those.

## Steps

1. Links by path, on GitHub, GitLab and Bitbucket.  Done.
2. Lookup in GitHub's list of files.  Done.
3. The same for an API defect's stack trace, whose frames also have a
   path and line, but are kept as text.
4. Fill a code defect's empty Run and Source fields from its example's
   run.
