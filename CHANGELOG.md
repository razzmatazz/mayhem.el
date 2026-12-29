# Changelog
All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [Unreleased]
* A backtrace's source files link to their line on GitHub, GitLab or Bitbucket, at the commit of the crash's run, when that can be told
* On GitHub, the repository's list of files tells where a backtrace's file is, moved by the build or not (`mayhem-github-lookup`); private repositories need `mayhem-github-token`
* The cache drops what was last fetched over 30 days ago, as it opens (`mayhem-sync-keep-for`)
* A page shown again, as with `C-x b`, refetches what is no longer fresh, as reopening it does
* A going run's page out of sight no longer refetches itself; it catches up once shown
* Pages out of sight no longer redraw on each change, only once shown again
* `mayhem-run-refresh-interval` of 0 stops a going run's page refetching on its own
* A pinned heading starts with the page's status: a run's, a defect's state and severity, a target's latest run's
* A pinned heading keeps to the page's width (`mayhem-max-width`)
* vui pins the heading in the header line now: update vui to its 2026-11-10 snapshot or later
* A sync store made by a newer mayhem.el is recreated, not refused
* A page scrolled past its heading keeps it in the header line; a click on it goes to the top (`mayhem-sticky-title`)
* `C-c C-o` and `mayhem-copy-url` take the row or link at point, else the page
* `mayhem-copy-url` copies the page's web app link; with `C-u`, its short reference, as `o/p/t/7`
