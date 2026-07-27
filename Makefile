.PHONY: help config deploy-mgmt deploy-core migrate-db build-services build-service build-templates build-template register-templates register-template build-ui check-api-health letsencrypt install-cli deploy-firewall lint destroy-all

## Show this help
help:
	@awk '/^## /{desc=substr($$0,4)} /^[a-z][a-z-]+:/{printf "  %-20s %s\n", substr($$1,1,length($$1)-1), desc}' $(MAKEFILE_LIST)

## Deploy the entire Open TRE
all: deploy-mgmt deploy-core migrate-db build-services build-templates register-templates build-ui check-api-health

## Set up configuration
config:
	@./config/apply-config.sh

## Deploy management
deploy-mgmt:
	@./mgmt/deploy-mgmt.sh

## Deploy core
deploy-core:
	@./core/deploy-core.sh

## Migrate the database
migrate-db:
	@./db/migrate-db.sh

## Build services
build-services:
	@./services/build-services.sh

## Build a single service (make build-service SERVICE=api)
build-service:
	$(if $(SERVICE),,$(error SERVICE is required, e.g. make build-service SERVICE=api))
	@./services/build-services.sh --service $(SERVICE)

## Build templates
build-templates:
	@./templates/build-templates.sh

## Build a single template (make build-template TEMPLATE=workspaces/base)
build-template:
	$(if $(TEMPLATE),,$(error TEMPLATE is required, e.g. make build-template TEMPLATE=workspaces/base))
	@./templates/build-templates.sh --template $(TEMPLATE)

## Register templates
register-templates:
	@./templates/register-templates.sh

## Register a single template (make register-template TEMPLATE=workspaces/base)
register-template:
	$(if $(TEMPLATE),,$(error TEMPLATE is required, e.g. make register-template TEMPLATE=workspaces/base))
	@./templates/register-templates.sh --template $(TEMPLATE)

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

## Deploy firewall shared service
deploy-firewall:
	@./common/scripts/deploy-firewall-shared-service.sh

## Lint
lint:
	@./common/scripts/lint.sh

## Destroy an OpenTRE instance
destroy-all:
	@./common/scripts/delete-opentre.sh
