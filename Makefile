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
.PHONY: all packages setup audit lint help

all: packages setup ## Install packages at LEVEL, then run every stage with -y

packages: ## Install Debian packages: LEVEL=base|standard|extra|cleanup|zfs|kvm
	bin/manage-deb-packages.sh $(LEVEL)

setup: ## Run every scripts/NN-*.sh stage non-interactively
	bin/run-scripts.sh -y

audit: ## List manually installed packages not covered by any level
	bin/manage-deb-packages.sh audit

lint: ## Run shellcheck over bin/, scripts/, and tools/bin/
	shellcheck $(SHELL_SOURCES)

help: ## Show this help
	@awk 'BEGIN {FS = ":.*## "} /^[a-z]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
