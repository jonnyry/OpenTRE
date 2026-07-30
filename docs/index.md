---
layout: default
title: Getting started
---

# Open TRE

An Open Source Trusted Research Environment, built for Azure. 

## Aims:

1. Reduce cost, scale to zero where possible

2. Improve developer & administrator & user experience

3. Improve user experience

## Issues / suggestions?

Please [create a GitHub issue](https://github.com/jonnyry/OpenTRE/issues) or reach out to [jonny@vitalsigns.net](mailto:jonny@vitalsigns.net).

Thank you for your support.

## Pre-requisites

A local machine with:

  - an x86 64 bit processor
  - [Docker Desktop](https://www.docker.com/products/docker-desktop/)
  - [Visual Studio Code](https://code.visualstudio.com/)
  - [Visual Studio Code Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers)
  - A Git client such as [GitHub Desktop](https://desktop.github.com/download/)

A Microsoft Entra Tenant with:
  - an Azure Subscription to deploy to

A user account with:
  - access to the Tenant
  - for the initial `make setup` phase:
    - either Entra [Global Administrator role, or Application Administrator + User Administrator](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference) roles over the Tenant
    - [Owner role](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) over the Azure Subscription
  - for the subsequent deployment phase:
    - [Owner role](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) over the Azure Subscription

Optionally if you wish to deploy from GitHub Actions:

  - a GitHub account

## Getting Started

### Part 1: Set up Open TRE Dev Container in Visual Studio Code

The Open TRE deployment process uses a [Dev Container](https://code.visualstudio.com/docs/devcontainers/containers) - a self contained development environment - within Visual Studio Code.  Follow the steps below to set up your Dev Container

1. Clone the [Open TRE GitHub repo](https://github.com/jonnyry/OpenTRE) to your local machine.

   For GitHub Desktop, visit the Open TRE repo, click Code and then 'Open with GitHub Desktop':

   <img src="images/github-clone-in-desktop.png" width="350px" alt="VS Code open in container prompt" />
   <p></p>

2. Open the cloned directory in VS Code.

3. The following prompt will show, typically in the bottom right corner, click Reopen in Container:

   <img src="images/vscode-open-in-container.png" width="450px" alt="VS Code open in container prompt" />
   <p></p>

4. Click the Trust Folder & Continue prompt and the [Dev Container](https://code.visualstudio.com/docs/devcontainers/containers) will be built:

   <img src="images/vscode-trust-folder.png" width="450px" alt="VS Code trust folder prompt" />
   <p></p>

5. The Dev Container will take several minutes to build.  Once the Dev Container is built the explorer pane will show the project is opened in a Dev Container:   

   <img src="images/vscode-explorer-pane.png" width="300px" alt="VS Code explorer pane" />

### Part 2: Determine your deployment method

Open TRE can be deployed:

- From your local machine via `make` commands within the Dev Container

- Or via GitHub Actions (CI/CD)

You may switch between them, for example if you initially deploy using `make` commands, you may run subsequent upgrades via GitHub Actions.

If you wish to deploy via GitHub Actions, please:

- [fork](https://docs.github.com/en/pull-requests/how-tos/work-with-forks/fork-a-repo) the [Open TRE repository](https://github.com/jonnyry/OpenTRE) into an organisation or personal GitHub account
- set up an [environment](https://docs.github.com/en/actions/concepts/workflows-and-actions/deployment-environments) under the repository, e.g. `test`

If you decide to use local `make` commands now, you can set up GitHub Actions at a later date.

### Part 3: Choose an identifier for your Open TRE instance

Choose an `opentreid` for your Open TRE instance:

 - It must be between 3 and 12 lowercase alphanumeric characters long.
 - It must be globally unique
 - If you are planning to deploy multiple Open TRE instances, use a separate identifier for each, for example: `mytredev`, `mytreprod`.

The `opentreid` is used to construct most Azure resource names, such as resource groups and storage accounts, and the default URL.

> **[TODO]** Add details of name check tool

### Part 4: Set up your Open TRE `config.yaml`

1. Open `config/config.sample.yaml` and then save it as `config.yaml` to create your own copy.

   <img src="images/vscode-config-yaml.png" width="800px" alt="VS Code config.yaml" />
   <p></p>

2. Fill in mandatory values marked `__REPLACE__`:

   | config variable | description |
   |-----|-----|
   | `opentreid` | Short identifier for this Open TRE instance. Must be lowercase alphanumeric only - no hyphens, underscores, or spaces.  |
   | `azure_tenant_id` | [Microsoft Entra Tenant ID](https://learn.microsoft.com/en-us/azure/azure-portal/get-subscription-tenant-id) |
   | `azure_subscription_id` | [Azure Subscription ID](https://learn.microsoft.com/en-us/azure/azure-portal/get-subscription-tenant-id) |
   | `azure_location` | [Azure region](https://learn.microsoft.com/en-us/azure/reliability/regions-list) for resource deployment (e.g. `uksouth`, `eastus`) |

3. The `deployer` section is optional and can be left blank for standard local deployment.

   | config variable | description |
   |-----|-----|
   | `deployer.local.deploying_user_upn` | Only needed if a different user will deploy locally than the one running `make setup` — fill in their UPN to grant them deployment access instead. |

3. If you are planning to deploy via GitHub Actions, please also fill in the `deployer.github_actions` section.

   Ensure you have forked the Open TRE repository, and set up an [environment](https://docs.github.com/en/actions/concepts/workflows-and-actions/deployment-environments) under the repository first.

   | config variable | description |
   |-----|-----|
   | `github_owner` | GitHub username, or the name of your GitHub organization, of where you have forked the Open TRE repository to.  |
   | `github_repo` | Name of the GitHub repository fork. |
   | `github_env` | GitHub environment name, under your repository.


3. Customise optional values under the `opentre` section.  Please refer to the [`config/schema.yaml`](https://github.com/jonnyry/OpenTRE/blob/main/config/schema/schema.yaml) for details on each field.

   > **[TODO]** Add page on optional fields

### Part 4: Run `make setup`

1. Ensure your user account has:

   - either Entra [Global Administrator role, or Application Administrator + User Administrator](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference) roles over the Tenant
   - [Owner role](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) over the Azure Subscription

   before you continue, or this step will fail.

2. Open a Dev Container terminal:

   From the VS Code menu, click Terminal, then New Terminal.

3. At the Dev Container terminal, run:

   ```
   az login
   ```

   Ensure you have selected the subscription you wish to deploy to.

4. If you are deploying from GitHub Actions, also run:

   ```
   gh auth login
   ```

   and login with your GitHub account.

5. Then run:

   ```
   make setup
   ```

   <img src="images/vscode-make-setup.png" width="800px" alt="VS Code terminal running make setup" />
   <p></p>

   and follow the prompts.

<p>&nbsp;</p>

> **Note** `make setup` is an initial bootstrap step, before running the Open TRE deployment.  It performs the following actions:
>
> - generates an application manifest file `manifest.generated.env`, used by subquent deployment steps
> - creates application Entra identities for your Open TRE instance
> - ensures the deploying user's account has permissions for local deployment (yours, by default — see `deployer.local.deploying_user_upn`)
> - if are deploying from GitHub, it also:
>   - creates a GitHub OIDC service principal
>   - upload secrets from the manifest to your GitHub repository

### Part 5: Deploy Open TRE

#### Part 5a: Deploying using `make` from the devcontainer

1. Run:

   ```
   make all
   ```

2. Get a cup of tea - this will take roughly an hour.

3. Once this complete, run:

   ```
   make letsencrypt
   ```
   to provision a certificate for the Open TRE portal.


#### Deploying using GitHub Actions

> **[TODO]** 

### Part 6: Set up an initial user

1. Visit the Open TRE portal at:

   `https://[opentreid].[azure_location].cloudapp.azure.com/`
