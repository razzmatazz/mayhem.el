# The Emacs release to run, e.g. 29.1, 30.2 or 31.1, see the Dockerfile.
EMACS ?= 31.1
# The releases CI runs, as in .github/workflows/test.yml, for `make ci-all'.
EMACS_ALL := 29.1 30.2 31.1
IMAGE := mayhem-el-test:emacs-$(EMACS)

DOCKER := $(shell command -v docker 2>/dev/null || command -v podman 2>/dev/null)
ifeq ($(DOCKER),)
  $(error Neither docker nor podman found on PATH)
endif

# Podman's multi-stage builds ask the registry about a base image it has,
# for some 30s a stage (containers/podman#27779), so one stored is used as
# is.  BASE_IMAGE is the Dockerfiles' FROM.
BASE_IMAGE := ubuntu:26.04
NO_PULL = $(if $(findstring podman,$(DOCKER)),$(shell $(DOCKER) image inspect $(BASE_IMAGE) >/dev/null 2>&1 && echo --pull=never))

# Every container runs as the host's user, with no capabilities nor
# privileges to gain, and no network but where it fetches something.  The
# tree is read-only but for what a check writes: .eldev, where Eldev keeps
# the packages and test results.  Rootless podman's root is the host's
# user already (`--userns=keep-id' races when several containers start).
ROOTLESS := $(if $(findstring podman,$(DOCKER)),$(shell $(DOCKER) info --format '{{.Host.Security.Rootless}}' 2>/dev/null))
CONTAINER_USER = $(if $(filter true,$(ROOTLESS)),,--user $$(id -u):$$(id -g))
ISOLATED = --rm --cap-drop all --security-opt=no-new-privileges --pids-limit=200 \
  $(CONTAINER_USER) -e HOME=/tmp
# CI, as GitHub Actions sets it, turns on Eldev's retrying of failed
# package archive fetches.
RUN_ONLINE = $(DOCKER) run $(ISOLATED) -e CI \
  -v "$(CURDIR)":/src:ro -v "$(CURDIR)/.eldev":/src/.eldev -w /src $(IMAGE)
RUN = $(DOCKER) run $(ISOLATED) --network=none \
  -v "$(CURDIR)":/src:ro -v "$(CURDIR)/.eldev":/src/.eldev -w /src $(IMAGE)

.PHONY: ci ci-all image deps deps-if-stale clean compile lint test melpazoid melpazoid-prepare \
  melpazoid-image melpazoid-check screenshots bench update-architecture-md

# What ci runs at once.  ci-all runs melpazoid, which is the same on every
# release, with 31.1's only.
CI_CHECKS ?= compile lint test melpazoid

# Build the image and install the dependencies, then run compile, lint,
# test and melpazoid in parallel, as they are independent.  Each can also
# run on its own once ci has run.  Each check's output goes to
# .ci/EMACS-CHECK.log, as run at once they would interleave; the end is a
# line per check, a failed one's findings under it: its log but for the
# tests passed, the files compiled clean and the linter's progress.
CI_NOISE := ^ *passed |: no warnings$$|^Indenting region|^Running linter|^$$
ci: clean
	$(MAKE) image
	$(MAKE) deps-if-stale
	@mkdir -p .ci
	@for c in $(CI_CHECKS); do \
	  ( $(MAKE) -s $$c > .ci/$(EMACS)-$$c.log 2>&1; echo $$? > .ci/$(EMACS)-$$c.status ) & \
	done; \
	wait; \
	echo "== Emacs $(EMACS)"; \
	failed=0; \
	for c in $(CI_CHECKS); do \
	  if [ "$$(cat .ci/$(EMACS)-$$c.status)" = 0 ]; then echo "$$c: ok"; \
	  else failed=1; echo "$$c: failed, see .ci/$(EMACS)-$$c.log"; \
	    grep -vE "$(CI_NOISE)" .ci/$(EMACS)-$$c.log | grep -v "^make" | sed "s/^/    /"; fi; \
	done; \
	exit $$failed

# ci on every release CI runs, at once: each release has its own image,
# and its own .eldev/VERSION.  Each run's output goes to .ci/VERSION.log;
# a failed one's checks are printed, as ci ends, or its end when it
# failed before them, as when the image or the dependencies did.
ci-all:
	@mkdir -p .ci
	@for v in $(EMACS_ALL); do \
	  checks="compile lint test"; [ $$v = 31.1 ] && checks="$$checks melpazoid"; \
	  ( $(MAKE) ci EMACS=$$v CI_CHECKS="$$checks" > .ci/$$v.log 2>&1; \
	    echo $$? > .ci/$$v.status ) & \
	done; \
	wait; \
	failed=0; \
	for v in $(EMACS_ALL); do \
	  if [ "$$(cat .ci/$$v.status)" = 0 ]; then echo "Emacs $$v: ok"; \
	  else failed=1; echo "Emacs $$v: failed, see .ci/$$v.log"; \
	    if grep -q "^== Emacs" .ci/$$v.log; then \
	      sed -n "/^== Emacs/,\$$p" .ci/$$v.log | sed 1d | grep -v "^make" | sed "s/^/  /"; \
	    else tail -20 .ci/$$v.log; fi; fi; \
	done; \
	exit $$failed

image:
	$(DOCKER) build $(NO_PULL) --build-arg EMACS=$(EMACS) -t $(IMAGE) .

# The linter too, as lint and test run at once, against the same .eldev.
# Then upgraded, as prepare keeps what is installed: vui comes from MELPA
# snapshots, which `(vui "0.1")' all satisfy, so mayhem is checked
# against the latest, as users install it.
deps:
	@mkdir -p .eldev/$(EMACS) && rm -f $(DEPS_STAMP)
	$(RUN_ONLINE) sh -c 'eldev prepare build test lint exec && eldev upgrade'
	@$(DEPS_KEY) > $(DEPS_STAMP)

# What decides the dependencies: Eldev, mayhem.el's Package-Requires and
# the image, so the Emacs build.  `make deps' stamps it once it succeeds.
DEPS_KEY = { cat Eldev; grep '^;; Package-Requires:' mayhem.el; \
  $(DOCKER) image inspect --format '{{.Id}}' $(IMAGE); } | cksum
DEPS_STAMP = .eldev/$(EMACS)/deps.stamp
# Minutes a stamp stays good: a day, so new vui snapshots are still checked.
DEPS_MAX_AGE ?= 1440

# deps, unless its stamp is current: what ci runs, so that each run does
# not ask the package archives again, as MELPA limits requests.
deps-if-stale:
	@if [ -d .eldev/$(EMACS)/packages ] && [ -f $(DEPS_STAMP) ] \
	    && [ "$$($(DEPS_KEY))" = "$$(cat $(DEPS_STAMP))" ] \
	    && [ -n "$$(find $(DEPS_STAMP) -mmin -$(DEPS_MAX_AGE))" ]; then \
	  echo "deps: fetched under $(DEPS_MAX_AGE) minutes ago, not again; make deps does"; \
	else $(MAKE) deps; fi

clean:
	find . -maxdepth 1 -name '*.elc' -delete

# Compile a copy, so the .elc files do not land next to the sources while
# lint and test run alongside.  Only what compiling reads: copying .git
# fails when git rewrites its index meanwhile.  The tests are compiled
# too, and the screenshot driver, which only `make screenshots' runs.
compile:
	$(RUN) sh -c "mkdir -p /tmp/build/.eldev \
	  && cp -a /src/Eldev /src/*.el /src/test /tmp/build \
	  && cp -a /src/.eldev/$(EMACS) /tmp/build/.eldev \
	  && cd /tmp/build && eldev compile --warnings-as-errors --set all"

# checkdoc, package-lint and elisp-lint, as the Eldev file says, then
# check-declare, then that docs/architecture.md's module graph is current.
lint:
	$(RUN) sh -c 'eldev lint && eldev exec -R --file tools/check-declare.el \
	  && emacs -Q --batch -l tools/module-graph.el check'

test:
	$(RUN) eldev test $(wildcard test/*-tests.el)

# melpazoid, as MELPA's reviewers run it on a submission, in two
# containers, so it does not run on the host.  First its checks of the
# recipe and the package: tools/melpazoid.py runs melpazoid.py in our
# image, given a copy of what MELPA packages (it copies the whole tree),
# up to where melpazoid would build its own image.  It exits 0 on what it
# only reports, so any "━" section, which it prints for each check that
# found something, fails here too.  Then the byte-compile, checkdoc and
# package-lint in melpazoid's own image, an Emacs 31 built without SQLite,
# so a function only some builds have shows.  It is built and run with
# melpazoid's Makefile, from a copy of its checkout with the files the
# first step wrote, and fails on a "━" section too.  Its make, under ci's
# -j, would warn of the jobserver.  The steps are also targets of their
# own: CI builds melpazoid's image between them, with its layers cached,
# as building it compiles Emacs.  The layer installing the dependencies
# is cached on _requirements.el, which names only `(vui "0.1")': the vui
# that deps installed is added to it, so a new vui builds it again.
MELPAZOID_COMMIT := fcf5d883c6ced74ba16963d48c9e9e0bf0a1ff37
MELPAZOID_RECIPE := (mayhem :fetcher github :repo "razzmatazz/mayhem.el")
MELPAZOID_MAKE = MAKEFLAGS= MFLAGS= $(MAKE) -s -C .ci/melpazoid-build DOCKER="$(DOCKER)" \
  DOCKER_OUTPUT="$(NO_PULL)" PACKAGE_MAIN="$$(cat .ci/melpazoid-out/package-main)"

melpazoid:
	@$(MAKE) -s melpazoid-prepare && $(MAKE) -s melpazoid-image && $(MAKE) -s melpazoid-check

melpazoid-prepare:
	@mkdir -p .ci/melpazoid
	@$(DOCKER) run $(ISOLATED) -v "$(CURDIR)/.ci/melpazoid:/melpazoid" -w /melpazoid $(IMAGE) \
	  sh -c 'if [ ! -d .git ]; then git clone -q https://github.com/riscy/melpazoid .; fi; \
	    git cat-file -e $(MELPAZOID_COMMIT) 2>/dev/null || git fetch -q origin; \
	    git checkout -q $(MELPAZOID_COMMIT)'
	@rm -rf .ci/melpazoid-src .ci/melpazoid-out .ci/melpazoid-build
	@mkdir -p .ci/melpazoid-src/mayhem .ci/melpazoid-out
	@cp -p *.el LICENSE .ci/melpazoid-src/mayhem
	@$(DOCKER) run $(ISOLATED) \
	  -v "$(CURDIR)/.ci/melpazoid:/melpazoid:ro" \
	  -v "$(CURDIR)/.ci/melpazoid-src/mayhem:/mayhem:ro" \
	  -v "$(CURDIR)/tools/melpazoid.py:/melpazoid-checks.py:ro" \
	  -v "$(CURDIR)/.ci/melpazoid-out:/out" -w /out \
	  -e RECIPE='$(MELPAZOID_RECIPE)' -e LOCAL_REPO=/mayhem -e WARN_IS_ERROR=true -e NO_COLOR=1 \
	  $(IMAGE) python3 -I /melpazoid-checks.py /melpazoid > .ci/melpazoid-report.txt 2>&1; \
	  status=$$?; cat .ci/melpazoid-report.txt; \
	  if [ $$status != 0 ] || grep -q '^━ ' .ci/melpazoid-report.txt; then \
	    echo "melpazoid: found something, see above"; exit 1; fi
	@cp -a .ci/melpazoid .ci/melpazoid-build && rm -rf .ci/melpazoid-build/pkg && \
	  cp -a .ci/melpazoid-out/. .ci/melpazoid-build
	@echo ";; $$(ls .eldev/$(EMACS)/packages | grep '^vui-' | sort | tail -1)" \
	  >> .ci/melpazoid-build/_requirements.el

# Its build's log shows only when the build fails.  Its FROM is
# BASE_IMAGE too, so Podman skips the registry for it, as for ours.
melpazoid-image:
	@$(MELPAZOID_MAKE) image > .ci/melpazoid-image.txt 2>&1 || \
	  { cat .ci/melpazoid-image.txt; echo "melpazoid: its image failed to build, see above"; exit 1; }

# As melpazoid's `make test', without building its image again.
melpazoid-check:
	@$(DOCKER) run --rm --network=none --cap-drop all --security-opt=no-new-privileges \
	  --pids-limit=50 melpazoid > .ci/melpazoid-test.txt 2>&1; cat .ci/melpazoid-test.txt; \
	  if grep -q '^━ ' .ci/melpazoid-test.txt; then \
	    echo "melpazoid: found something, see above"; exit 1; fi

# Time mayhem-jump's search on a large made-up store, see tools/bench.el.
# BENCH_WORKSPACES, BENCH_PROJECTS, BENCH_TARGETS and BENCH_RUNS set its
# sizes, e.g. `make bench BENCH_TARGETS=8000'.
bench:
	$(MAKE) image
	$(MAKE) deps-if-stale
	$(DOCKER) run $(ISOLATED) --network=none \
	  -e BENCH_WORKSPACES -e BENCH_PROJECTS -e BENCH_TARGETS -e BENCH_RUNS \
	  -v "$(CURDIR)":/src:ro -v "$(CURDIR)/.eldev":/src/.eldev -w /src $(IMAGE) \
	  eldev exec -R --file tools/bench.el

SCREENSHOTS_IMAGE := mayhem-el-screenshots

# Rewrite docs/screenshots/, from made-up data, in a GUI Emacs
# under a virtual X display.  After compile, which checks the driver: a GUI
# Emacs failing to load it would wait for good.
screenshots: compile
	$(DOCKER) build $(NO_PULL) -q -t $(SCREENSHOTS_IMAGE) -f test/screenshots/Dockerfile .
	$(DOCKER) run $(ISOLATED) --init --network=none -v "$(CURDIR)":/src:ro \
	  -v "$(CURDIR)/docs/screenshots":/src/docs/screenshots -w /src $(SCREENSHOTS_IMAGE) \
	  test/screenshots/run.sh

# Rewrite docs/architecture.md's module graph and table from the sources.
update-architecture-md:
	$(DOCKER) run $(ISOLATED) --network=none -v "$(CURDIR)":/src:ro \
	  -v "$(CURDIR)/docs":/src/docs -w /src $(IMAGE) \
	  emacs -Q --batch -l tools/module-graph.el
