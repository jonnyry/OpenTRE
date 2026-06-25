.PHONY: help config deploy-mgmt deploy-core build-services build-templates build-ui lint destroy-all

## Show this help
help:
	@awk '/^## /{desc=substr($$0,4)} /^[a-z][a-z-]+:/{printf "  %-15s %s\n", substr($$1,1,length($$1)-1), desc}' $(MAKEFILE_LIST)

## Set up configuration
config:
	@./config/setup.sh

## Deploy management
deploy-mgmt:
	@./deploy-mgmt/deploy-mgmt.sh

## Deploy core
deploy-core:
	@./core/deploy-core.sh

## Build services
build-services:
	@./services/build-services.sh

## Build templates
build-templates:
	@./templates/build-templates.sh

## Build templates
build-ui:
	@./ui/build-ui.sh

## Lint
lint:
	@./common/scripts/lint.sh

## Destroy an OpenTRE instance
destroy-all:
	@./common/scripts/delete-opentre.sh