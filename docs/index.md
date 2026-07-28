An Open Source Trusted Research Environment, built for Azure. 

## Aims:

1. Reduce cost, scale to zero where possible

2. Improve developer & administrator & user experience

3. Improve user experience

## Issues / suggestions?

Please [create a GitHub issue](https://github.com/jonnyry/OpenTRE/issues) or reach out to [jonny@vitalsigns.net](mailto:jonny@vitalsigns.net).


## Pre-requisites

A local machine with:
  - [Docker Desktop](https://www.docker.com/products/docker-desktop/)
  - [Visual Studio Code](https://code.visualstudio.com/)
  - [Visual Studio Code Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers)
  - A Git client such as [GitHub Desktop](https://desktop.github.com/download/)

A Microsoft Tenant with:

- an Azure Subscription to deploy to
- a Microsoft account with:
  - access to the Tenant
  - Either Entra [Global Administrator role](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference), or (Application Administrator or Cloud Application Administrator) + Groups Administrator) role over the tenant
  - [Owner role](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) over the Azure subscription

Optionally if you wish to deploy from GitHub Actions:

   > **TODO**


## Getting Started

### Part 1: Set up Open TRE in VS Code

1. Clone the Open TRE GitHub repo to your local machine https://github.com/jonnyry/OpenTRE
2. Open the cloned directory in VS Code.
3. The following prompt will show, click Reopen in Container:

   <img src="images/vscode-open-in-container.png" width="450px" alt="VS Code open in container prompt" />
   <p></p>

4. Click the Trust Folder & Continue prompt and the devcontainer will be built:

   <img src="images/vscode-trust-folder.png" width="450px" alt="VS Code trust folder prompt" />
   <p></p>

5. The devcontainer will take several minutes to build.  Once the devcontainer is built the explorer pane will show the project is opened in a devcontainer:   

   <img src="images/vscode-explorer-pane.png" width="350px" alt="VS Code explorer pane" />


### Part 2: Determine your deployment options

You may deploy via one of the following methods:

- Deployment via `make` commands from the devcontainer terminal

- Deploy via GitHub Actions

You may also use both, for example if you initially deploy Open TRE with GitHub Actions, a subsequent upgrade may be run using `make` commands in the devcontainer.

In order to deploy via GitHub Actions, please:
- fork the Open TRE repository into an organisation or personal GitHub account
- set up an [environment](https://docs.github.com/en/actions/concepts/workflows-and-actions/deployment-environments) under the repository, e.g. `test`

### Part 3: Set up your Open TRE `config.yaml`

1. Open `config/config.sample.yaml` and then save it as `config.yaml` to create your own personalised copy.

   <img src="images/vscode-config-yaml.png" width="800px" alt="VS Code config.yaml" />
   <p></p>

2. Fill in any mandatory values marked `__REPLACE__`:

   | config variable | description |
   |-----|-----|
   | `opentreid` | Short identifier for this Open TRE instance. Used as a component in all generated resource names. Must be lowercase alphanumeric only — no hyphens, underscores, or spaces.  |
   | `github_owner` | If deploying via GitHub Actions, the GitHub organisation or user.  |
   | `github_repo` | If deploying via GitHub Actions, the GitHub repo. |
   | `github_env` | If deploying via GitHub Actions, the [GitHub environment](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) | 
   | `azure_tenant_id` | Microsoft Tenant ID |
   | `azure_subscription_id` | Azure Subscription ID |
   | `azure_location` | Azure region for resource deployment (e.g. `uksouth`, `eastus`) |

   > **NOTE** The `github` section is undergoing development.  If you are deploying locally only, please set the following defaults for now:
   > - `github_owner: jonnyry`
   > - `github_repo: OpenTRE`
   > - `github_env: dev`


3. Customise optional values under the `opentre` section.  Please refer to the [`config/schema.yaml`](https://github.com/jonnyry/OpenTRE/blob/main/config/schema/schema.yaml) for details on each field

### Part 4: Apply the config

1. From the devcontainer terminal, run:

   ```
   az login
   ```

   Ensure you are logged in to the subscription you wish to deploy to.

2. Then run:

   ```
   make config
   ```

   <img src="images/vscode-make-config.png" width="500px" alt="VS Code terminal running make config" />
   <p></p>

   and follow the prompts.


### Part 5: Deploy Open TRE

#### Deploying using `make` from the devcontainer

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
