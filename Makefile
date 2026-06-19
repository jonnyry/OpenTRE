.PHONY: help config build-services build-templates lint

## Show this help
help:
	@awk '/^## /{desc=substr($$0,4)} /^[a-z][a-z-]+:/{printf "  %-15s %s\n", substr($$1,1,length($$1)-1), desc}' $(MAKEFILE_LIST)

## Set up configuration
config:
	@./config/setup.sh

## Build services
build-services:
	@./services/build-services.sh

## Build templates
build-templates:
	@./templates/build-templates.sh

## Lint
lint:
	@./common/scripts/lint.sh