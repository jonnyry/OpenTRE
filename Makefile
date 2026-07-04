.PHONY: help apply-config deploy-mgmt deploy-core build-services build-templates build-ui check-api-health letsencrypt install-cli lint destroy-all

## Show this help
help:
	@awk '/^## /{desc=substr($$0,4)} /^[a-z][a-z-]+:/{printf "  %-15s %s\n", substr($$1,1,length($$1)-1), desc}' $(MAKEFILE_LIST)

## Set up configuration
apply-config:
	@./config/apply-config.sh

## Deploy management
deploy-mgmt:
	@./mgmt/deploy-mgmt.sh

## Deploy core
deploy-core:
	@./core/deploy-core.sh

## Build services
build-services:
	@./services/build-services.sh

## Build templates
build-templates:
	@./templates/build-templates.sh

## Build UI
build-ui:
	@./ui/build-ui.sh

## Check API health
check-api-health:
	@./services/check-api-health.sh

## Obtain Let's Encrypt certificate
letsencrypt:
	@./common/scripts/letsencrypt/letsencrypt.sh

## Install Open TRE CLI
install-cli:
	@./cli/install-cli.sh

## Lint
lint:
	@./common/scripts/lint.sh

## Destroy an OpenTRE instance
destroy-all:
	@./common/scripts/delete-opentre.sh
