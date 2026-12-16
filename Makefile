# Thin wrapper over the two entry points in bin/.
#
#   make                     # packages (base) + setup, non-interactive
#   make packages LEVEL=extra
#   make lint
#
# The recipes call the scripts directly, so their exit codes stop make
# exactly as `a && b` would.

LEVEL ?= base

# Live shell code only; attic/ is archived and intentionally unlinted.
SHELL_SOURCES := $(wildcard bin/*.sh scripts/*.sh) $(wildcard tools/bin/*)

.DEFAULT_GOAL := all

.PHONY: all
all: packages setup ## Install packages at LEVEL, then run every stage with -y

.PHONY: packages
packages: ## Install Debian packages: LEVEL=base|standard|extra|cleanup|zfs|kvm
	bin/manage-deb-packages.sh $(LEVEL)

.PHONY: setup
setup: ## Run every scripts/NN-*.sh stage non-interactively
	bin/run-scripts.sh -y

.PHONY: audit
audit: ## List manually installed packages not covered by any level
	bin/manage-deb-packages.sh audit

.PHONY: lint
lint: ## Run shellcheck over bin/, scripts/, and tools/bin/
	shellcheck $(SHELL_SOURCES)

.PHONY: help
help: ## Show this help
	@awk 'BEGIN {FS = ":.*## "} /^[a-z]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
