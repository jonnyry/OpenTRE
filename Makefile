.PHONY: help config deploy-mgmt deploy-core build-services build-service build-templates build-template build-ui check-api-health letsencrypt install-cli lint destroy-all

## Show this help
help:
	@awk '/^## /{desc=substr($$0,4)} /^[a-z][a-z-]+:/{printf "  %-18s %s\n", substr($$1,1,length($$1)-1), desc}' $(MAKEFILE_LIST)

## Set up configuration
config:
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

## Build a single service (make build-service SERVICE=api)
build-service:
	@./services/build-services.sh --service $(SERVICE)

## Build templates
build-templates:
	@./templates/build-templates.sh

## Build a single template (make build-template TEMPLATE=workspaces/base)
build-template:
	@./templates/build-templates.sh --template $(TEMPLATE)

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
