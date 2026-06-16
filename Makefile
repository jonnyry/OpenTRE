.PHONY: help config test lint

## Show this help.
help:
	@awk '/^## /{desc=substr($$0,4)} /^[a-z][a-z-]+:/{printf "  %-15s %s\n", substr($$1,1,length($$1)-1), desc}' $(MAKEFILE_LIST)

## Do config setup
config:
	@./config/setup.sh

## Do testing
test:

## Do linting
lint:
	@./common/scripts/lint.sh