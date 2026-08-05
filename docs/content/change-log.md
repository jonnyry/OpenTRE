---
layout: default
title: Change log
permalink: /change-log/
---

# Change log

**v0.5.0-preview - 1 August 2026**

## Azure Service Bus → Postgres

The Azure Service Bus has been replaced with a Postgres database [`opentre_queue`](https://github.com/jonnyry/OpenTRE/blob/main/db/databases/opentre_queue/00002_schema.sql).

`for update skip locked` and `pg_notify` features are used to provide ordered transactional queue behaviour.

This change was motivated by several factors:

1. Azure Service Bus Premium cost (~$8000 pa)
2. Volume of messages not sufficient to jusitfy a dedicated message queue
3. It is not possible to stop the Service Bus without deleting it

Replacing the Service Bus with a database brings several benefits:

1. Reduction in cost
2. Ability to view queue history
3. Consolidation of two technologies into one

## Cosmos DB → Postgres

Cosmos DB has been replaced with a Postgres database [`opentre`](https://github.com/jonnyry/OpenTRE/blob/main/db/databases/opentre/00002_schema.sql).

The `jsonb` datatype are used to maintain the existing schema, and create minimal change in the API.

## Template system rewrite

Porter bundles have been replaced with plain Docker containers, and a rewritten Resource Processor, providing the same install mechanism, but differences in template declaration and invocation:

- all templates inherit from a common [base template image](https://github.com/jonnyry/OpenTRE/tree/main/templates/base-template), containing:
  - shared tooling (Open Tofu, az cli)
  - Terraform providers (e.g. azurerum, azapi)
  - helper scripts
  - authentication and backend initialisation for Open Tofu, and authentication for az cli is performed in the base image
- a less verbose [`template.yaml`](https://github.com/jonnyry/OpenTRE/blob/main/templates/workspace-services/guacamole/template.yaml) replaces [`porter.yaml`](https://github.com/microsoft/AzureTRE/blob/main/templates/workspace_services/guacamole/porter.yaml)
- `template_schema.json` remains unchanged
- the Resource Processor now supports list and complex types, removing the need for base 64 encoding
- template actions are defined as [shell scripts defined within the template](https://github.com/jonnyry/OpenTRE/blob/main/templates/workspace-services/guacamole/actions/install.sh)
- a standard `Dockerfile` is used instead of the old `Dockerfile.tmpl`
- Mongo DB is no longer required, since Porter has been removed

## OpenTofu

Terraform was replaced with [OpenTofu](https://opentofu.org/), which is available under a Mozilla Public License 2.0.

## Build system rewrite

The build system has been significantly rewritten to provide clearer code paths for developers and deployers, particularly when troubleshooting issues:

- a simpler [Makefile](https://github.com/jonnyry/OpenTRE/blob/main/Makefile) which each action calling a single script
- clearer console output
- a reduction in the use of environment and global variables
- a set of [Bash libraries](https://github.com/jonnyry/OpenTRE/tree/main/common/libraries) for common tasks

## GitHub Actions setup

Automation of the GitHub Actions setup flow:
- provisioning of the OIDC service principal during `make setup`
- automatic upload of GitHub secrets

## Smaller changes

### Deployment user Azure role assignments

Azure roles for the deploying user are now assigned up front during the `make setup` phase.

Previously this was done during the deployment phase, which led to terraform 'flip flopping' if you switched between deployment users or methods (e.g. from `make deploy-core` to GitHub Actions).

### Ability to disable cost reporting

Cost lookups fail on some subscriptions. A new [configuration flag](https://github.com/jonnyry/OpenTRE/blob/c29d67711a522797c6ec6a5cacc04be59e51cefb/config/config.sample.yaml#L26) allows this to be disabled. 

### GitHub Actions

[GitHub Actions workflows](https://github.com/jonnyry/OpenTRE/tree/main/.github/workflows) have been rewritten to make them more user friendly, and mirror the new build system.

