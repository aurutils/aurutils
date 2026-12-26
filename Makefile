PROGNM = aurutils
PREFIX ?= /usr
SHRDIR ?= $(PREFIX)/share
BINDIR ?= $(PREFIX)/bin
LIBDIR ?= $(PREFIX)/lib
ETCDIR ?= /etc
AURUTILS_LIB_DIR ?= $(LIBDIR)/$(PROGNM)
AURUTILS_VERSION ?= $(shell git describe --tags || true)
ifeq ($(AURUTILS_VERSION),)
AURUTILS_VERSION := 23.6
endif
AURUTILS_LIB := $(shell find lib/ -type f -name 'aur-*')
TEST_EXEC_PATH := $(CURDIR)/lib:$(CURDIR)/lib/pacman:$(CURDIR)/lib/aurweb:$(CURDIR)/lib/util
TEST_ENV = env AUR_ENV=/dev/null AUR_EXEC_PATH='$(TEST_EXEC_PATH)' PERL5LIB='$(CURDIR)/perl'
TEST_ENV += PATH="$(CURDIR):$$PATH"
# issue tests which do not use the network
ISSUE_OFFLINE := 0187 0257 0378 0403 0706 0925 0938 1112

.PHONY: shellcheck install build completion aur test issue-test test-shell

build: aur completion

aur: aur.in
	sed -e 's|AURUTILS_LIB_DIR|$(AURUTILS_LIB_DIR)|' \
	    -e 's|AURUTILS_VERSION|$(AURUTILS_VERSION)|' $< >$@
	chmod +x $@

completion:
	@$(MAKE) -C completions bash zsh

shellcheck: aur
	@shellcheck -x -f gcc -e 1071 $(AURUTILS_LIB)

test: aur shellcheck
# tests which run the source tree's lib/ through `aur`, with AUR_EXEC_PATH
# and PERL5LIB set here and ~/.config/aurutils/env ignored
	@failed=; for t in tests/lib/*/run $(ISSUE_OFFLINE:%=tests/issue/%/run); do \
	    $(TEST_ENV) "$$t" || failed="$$failed $$t"; \
	done; [ -z "$$failed" ] || { printf >&2 'failed: %s\n' $$failed; exit 1; }

# tests which use script paths directly
	@tests/parseopt-consistency
	@tests/completion-bash
	@tests/completion-zsh

# tests run with prove (1perl)
	@$(MAKE) -C perl test

# tests which query the AUR
issue-test: aur shellcheck
	@$(TEST_ENV) tests/issue-test

# interactive shell with the environment of the tests
test-shell:
	@$(TEST_ENV) $${SHELL:-/bin/bash}

install-aur: aur
	@install -Dm755 aur       -t '$(DESTDIR)$(BINDIR)'

install: install-aur
	@install -Dm755 $(AURUTILS_LIB) -t '$(DESTDIR)$(AURUTILS_LIB_DIR)'
	@install -Dm644 man1/*     -t '$(DESTDIR)$(SHRDIR)/man/man1'
	@install -Dm644 man7/*     -t '$(DESTDIR)$(SHRDIR)/man/man7'
	@install -Dm644 LICENSE    -t '$(DESTDIR)$(SHRDIR)/licenses/$(PROGNM)'
	@install -Dm644 README.md  -t '$(DESTDIR)$(SHRDIR)/doc/$(PROGNM)'
	@install -Dm644 examples/* -t '$(DESTDIR)$(SHRDIR)/doc/$(PROGNM)/examples'
	@install -dm755 '$(DESTDIR)$(ETCDIR)/$(PROGNM)'
	@$(MAKE) -C completions DESTDIR='$(DESTDIR)' install-bash install-zsh
	@$(MAKE) -C perl DESTDIR='$(DESTDIR)' install-perl
