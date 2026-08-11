.PHONY: help setup all deploy-mgmt build-services build-service deploy-core migrate-db build-ui check-api-health install-cli build-templates build-template register-templates register-template deploy-firewall letsencrypt unlock lock lock-status lint docs link-check dep-report merge-tracker destroy-all

## Show this help
help:
	@awk '/^## /{desc=substr($$0,4)} /^[a-z][a-z-]+:/{printf "  %-20s %s\n", substr($$1,1,length($$1)-1), desc}' $(MAKEFILE_LIST)

## Set up configuration
setup:
	@./config/setup.sh

## Deploy the entire Open TRE
all: deploy-mgmt build-services deploy-core migrate-db build-ui check-api-health install-cli build-templates register-templates deploy-firewall

## Deploy management
deploy-mgmt:
	@./mgmt/deploy-mgmt.sh

## Build services
build-services:
	@./services/build-services.sh

## Build a single service (make build-service SERVICE=api)
build-service:
	$(if $(SERVICE),,$(error SERVICE is required, e.g. make build-service SERVICE=api))
	@./services/build-services.sh --service $(SERVICE)

## Deploy core
deploy-core:
	@./core/deploy-core.sh

## Migrate the database
migrate-db:
	@./db/migrate-db.sh

## Build UI
build-ui:
	@./ui/build-ui.sh

## Check API health
check-api-health:
	@./services/check-api-health.sh

## Install Open TRE CLI
install-cli:
	@./cli/install-cli.sh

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

## Deploy firewall shared service
deploy-firewall:
	@./common/scripts/deploy-firewall-shared-service.sh

## Obtain Let's Encrypt certificate
letsencrypt:
	@./common/scripts/letsencrypt/letsencrypt.sh

## Open the network perimeter for deployment or maintenance
unlock:
	@./common/scripts/perimeter.sh unlock

## Close the network perimeter
lock:
	@./common/scripts/perimeter.sh lock

## Show the current state of the network perimeter
lock-status:
	@./common/scripts/perimeter.sh status

## Lint
lint:
	@./common/scripts/lint.sh

## Serve the docs site locally
docs:
	@./docs/serve-docs.sh

## Check the docs site for broken links
link-check:
	@./docs/link-check.sh

## Run and render the dependency report
dep-report:
	@python3 common/tools/dep_report.py . docs/static/dependency-report.html

## Update and render the merge tracker report
merge-tracker:
	@python3 common/tools/merge_tracker.py update --csv docs/reports/merge_tracker.csv
	@python3 common/tools/merge_tracker.py render --csv docs/reports/merge_tracker.csv --out docs/static/merge-tracker.html --format html

## Destroy an OpenTRE instance
destroy-all:
	@./common/scripts/delete-opentre.sh
