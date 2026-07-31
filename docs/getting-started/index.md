---
layout: default
title: Getting started
---

# Getting started

## Part 1: Pre-requisites

In order to deploy Open TRE to Azure, the following are required:

1. A local machine with:

   - an x86 64 bit processor
   - [Docker Desktop](https://www.docker.com/products/docker-desktop/)
   - [Visual Studio Code](https://code.visualstudio.com/)
   - [Visual Studio Code Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers)
   - A Git client such as [GitHub Desktop](https://desktop.github.com/download/)

2. A Microsoft Entra Tenant with:
   - an Azure Subscription to deploy to

3. A user account with:
   - access to the Tenant
   - for the initial `make setup` phase:
     - either Entra [Global Administrator role, or Application Administrator + User Administrator](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference) roles over the Tenant
     - Azure [Owner role](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) over the Subscription
   - for the subsequent deployment phase (deploying from local machine):
     - Azure [Owner, Storage Blob Data Owner and Key Vault Administrator](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) roles over the  Subscription

   If the Entra roles aren't available to you, ask your Entra administrator to run `make setup` on your behalf.

4. Optionally if you wish to deploy from GitHub Actions:

   - a GitHub account

## Part 2: Set up the Open TRE in Visual Studio Code

The Open TRE deployment process uses a [Dev Container](https://code.visualstudio.com/docs/devcontainers/containers) - a self contained development environment - within Visual Studio Code.  Follow the steps below to set up your Dev Container:

1. Clone the [Open TRE GitHub repo](https://github.com/jonnyry/OpenTRE) to your local machine.

   For GitHub Desktop, visit the Open TRE repo, click Code and then 'Open with GitHub Desktop':

   <img src="../images/github-clone-in-desktop.png" width="350px" alt="VS Code open in container prompt" />
   <p></p>

2. Open the cloned directory in VS Code.

3. The following prompt will show, typically in the bottom right corner, click 'Reopen in Container':

   <img src="../images/vscode-open-in-container.png" width="450px" alt="VS Code open in container prompt" />
   <p></p>

4. Click the 'Trust Folder & Continue' prompt and the [Dev Container](https://code.visualstudio.com/docs/devcontainers/containers) will be built:

   <img src="../images/vscode-trust-folder.png" width="450px" alt="VS Code trust folder prompt" />
   <p></p>

5. The Dev Container will take several minutes to build.  Once the Dev Container is built the explorer pane will show the project is opened in a Dev Container:   

   <img src="../images/vscode-explorer-pane.png" width="300px" alt="VS Code explorer pane" />
   <p></p>

## Part 3: Determine your deployment method

Open TRE can be deployed:

- From your local machine via `make` commands within the Dev Container

- Or via GitHub Actions (CI/CD)

You may switch between them, for example if you initially deploy using `make` commands, you may run subsequent upgrades via GitHub Actions.

If you decide to use local `make` commands now, you can set up GitHub Actions at a later date.

### Part 3b: Preparing for GitHub Actions deployment - forking the Open TRE repository

*(skip this sub section if you are deploying from your local machine)*

If you wish to deploy via GitHub Actions, please [fork](https://docs.github.com/en/pull-requests/how-tos/work-with-forks/fork-a-repo) the [Open TRE repository](https://github.com/jonnyry/OpenTRE) into your account:


   <img src="../images/github-fork-buttons.png" width="400px" alt="GitHub fork repository buttons" />
   <p></p>

This may be a organisation or personal GitHub account, determine the destination account by setting the Owner:

   <img src="../images/github-create-fork.png" width="600px" alt="GitHub create fork screen" />
   <p></p>

Also set up an [environment](https://docs.github.com/en/actions/concepts/workflows-and-actions/deployment-environments) under the repository, e.g. `test`

   <img src="../images/github-new-environment.png" width="600px" alt="GitHub create new environment" />
   <p></p>


## Part 4: Choose an identifier for your Open TRE instance

Choose an `opentreid` for your Open TRE instance:

 - It must be between 3 and 12 lowercase alphanumeric characters long
 - It must be globally unique
 - If you are planning to deploy multiple Open TRE instances, use a separate identifier for each, for example: `mytredev`, `mytreprod`

The `opentreid` is used to construct most Azure resource names, such as resource groups and storage accounts, and the default Open TRE default URL.

## Part 5: Set up your Open TRE `config.yaml`

1. Open `config/config.sample.yaml` and then save it as `config.yaml` to create your own copy.

   <img src="../images/vscode-config-yaml.png" width="800px" alt="VS Code config.yaml" />
   <p></p>

2. Fill in mandatory values marked `__REPLACE__`:

   | config variable | description |
   |-----|-----|
   | `opentreid` | Short identifier for this Open TRE instance. Must be lowercase alphanumeric only - no hyphens, underscores, or spaces.  |
   | `azure_tenant_id` | [Microsoft Entra Tenant ID](https://learn.microsoft.com/en-us/azure/azure-portal/get-subscription-tenant-id) |
   | `azure_subscription_id` | [Azure Subscription ID](https://learn.microsoft.com/en-us/azure/azure-portal/get-subscription-tenant-id) |
   | `azure_location` | [Azure region](https://learn.microsoft.com/en-us/azure/reliability/regions-list) for resource deployment (e.g. `uksouth`, `eastus`) |

3. Customise optional values under the `opentre` section.  Please refer to the [`config/schema.yaml`](https://github.com/jonnyry/OpenTRE/blob/main/config/schema/schema.yaml) for details on each field.

   > **[TODO]** Add page on optional fields

4. *(skip this step if you are deploying from your local machine and your user account has the pre-requisite Entra roles)*
   
   Otherwise please choose the option which matches your scenario:

   a. Deploying via GitHub Actions -
      
      Please also fill in the `deployer.github_actions` fields:

    | config variable | description |
    |-----|-----|
    | `github_owner` | GitHub username, or the name of your GitHub organization, of where you have forked the Open TRE repository to.  |
    | `github_repo` | Name of the GitHub repository fork. |
    | `github_env` | GitHub environment name, under your repository.

   b. Deploying from local machine, but your user account do not hold Entra roles, and an Entra administrator will run `make setup` in the next section on your behalf -
   
   Please fill in the `deployer.local` field, to be your users UPN:

   | config variable | description |
   |-----|-----|
   | `deploying_user_upn` | User Principal Name of the deploying user. Only required when the deploying user is different from the user (e.g. an Entra administrator) that will run `make setup`, otherwise leave blank. To determine your UPN please run `az ad signed-in-user show`.  |


## Part 6: Run `make setup`

1. Ensure your user account has:

   - either Entra [Global Administrator role, or Application Administrator + User Administrator](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference) roles over the Tenant
   - [Owner role](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) over the Azure Subscription

   Alternatively an Entra Administrator (with the above roles) may run this step your behalf.  In this case, please set `deploying_user_upn` in `config.yaml` to *your* [User Principal Name](https://learn.microsoft.com/en-us/cli/azure/ad/signed-in-user?view=azure-cli-latest#az-ad-signed-in-user-show).  

2. Open a Dev Container terminal:

   From the VS Code menu, choose 'Terminal', then 'New Terminal'.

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

   <img src="../images/vscode-make-setup.png" width="800px" alt="VS Code terminal running make setup" />
   <p></p>

   and follow the prompts.

<p>&nbsp;</p>

> **Note** `make setup` is an initial bootstrap step, before running the Open TRE deployment.  It performs the following actions:
>
> - generates an application manifest file `config/manifest.generated.env`, used by subquent deployment steps
> - creates application Entra identities and groups for your Open TRE instance
> - ensures the deploying user's account has permissions for deployment from the local machine
> - if are deploying from GitHub, it also:
>   - creates a GitHub OIDC service principal
>   - upload secrets from the manifest to your GitHub repository

## Part 6: Deploy Open TRE

### Part 6a: Deploying using `make` from the devcontainer

1. Run:

   ```
   make all
   ```

   <img src="../images/vscode-make-all.png" width="700px" alt="VS Code terminal running make all" />
   <p></p>

2. You might want to get a cup of tea or coffee - this will take roughly an hour.

   > **Info** `make all` runs multiple make targets in sequence to deploy Open TRE:
   > 
   > - deploy-mgmt 
   > - build-services 
   > - deploy-core 
   > - migrate-db 
   > - build-ui
   > - check-api-health 
   > - install-cli 
   > - build-templates 
   > - register-templates 
   > - deploy-firewall


3. Once this complete, run:

   ```
   make letsencrypt
   ```
   to provision a certificate for the Open TRE portal.

> **Deployment failed?** Please log a ticket on the [Open TRE GitHub site](https://github.com/jonnyry/OpenTRE/issues) and we endeavour to assist.


## Part 6b: Deploying using GitHub Actions

> **[TODO]** 

## Part 7: Verifying your Open TRE deployment

1. Check the API and backend health by running: 

   ```
   make check-api-health
   ```

   <img src="../images/vscode-make-check-api-health.png" width="700px" alt="VS Code terminal running make check-api-health" />
   <p></p>

2. Visit the Open TRE portal, at:

   `https://<opentreid>.<azure_region>.cloudapp.azure.com/`

   You will see an 'Access Denied' message currently - follow the next section to set yourself up a user.

   <img src="../images/opentre-no-roles.png" width="700px" alt="Open TRE portal access denied" />
   <p></p>


## Part 8: Set yourself up an Open TRE administrator

1. From the Entra portal, go to 'Enterprise Applications', and search for 'opentreid API' where opentreid is your chosen Open TRE identifier:

   <img src="../images/entra-enterprise-applications.png" width="500px" alt="Entra Enterprise Applications" />
   <p></p>

2. Open the Enterprise Application and click 'Add user/group':

   <img src="../images/entra-api-application.png" width="500px" alt="Entra API application" />
   <p></p>

3. Select your user and choose the 'TRE Administrators' role:

   <img src="../images/entra-application-add-user.png" width="500px" alt="Entra application add user screen" />
   <p></p>

4. Visit the Open TRE portal, log out, and log back in to pick up the new role change:

   <img src="../images/opentre-first-login.png" width="700px" alt="Open TRE portal first login" />
   <p></p>

5. Your Open TRE instance is now ready for workspace creation. 

## Part 9: Creating a workspace

> **[TODO]** 
