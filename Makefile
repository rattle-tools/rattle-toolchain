# Developer commands. `make help` lists them.
SHELL := /bin/bash
VERSION := $(shell cat VERSION)
IMAGE ?= rattle:dev

.PHONY: help package image test test-cleanroom lint gitlab-local verify-registries clean
help:            ## Show this help
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*## /\t/'
package:         ## Build dist/rattle-$(VERSION)-linux-x86_64.tar.gz (no bootstrap)
	scripts/package-toolchain.sh dist
image:           ## Build the Docker image from the archive ($(IMAGE))
	scripts/build-image.sh $(IMAGE)
test:            ## Smoke + proof tests inside $(IMAGE)
	scripts/verify.sh $(IMAGE)
test-cleanroom:  ## Archive-only test in a clean Ubuntu container
	scripts/cleanroom.sh examples/formal-verification bash -c '/tests/smoke/smoke.sh && /tests/verification/positive.sh . && /tests/verification/negative.sh .'
lint:            ## shellcheck + hadolint (via Docker)
	docker run --rm -v "$$PWD":/mnt -w /mnt koalaman/shellcheck:stable -x -S warning scripts/*.sh tests/*.sh tests/*/*.sh .devcontainer/*.sh
	docker run --rm -i -v "$$PWD/.hadolint.yaml":/.hadolint.yaml:ro hadolint/hadolint < Dockerfile
gitlab-local:    ## Emulate the GitLab template jobs locally
	tests/ci/gitlab-local.sh
verify-registries: ## Check GHCR and Docker Hub serve the same digest
	scripts/publish.sh verify $(VERSION)
clean:           ## Remove build outputs
	rm -rf dist
