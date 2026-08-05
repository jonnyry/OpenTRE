---
title: Getting started
---

# Getting started

Follow this guide to deploy Open TRE to Azure from your local machine in approximately 90 minutes.

GitHub Actions is also supported as a deployment method — see the [separate guide]() for details.

## Part 1: Pre-requisites

In order to deploy Open TRE to Azure, the following are required:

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
  - Azure [Owner role](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) over the Subscription
  - and:
    - Either Entra [Global Administrator](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference) role over the Tenant
    - Or [Application Administrator + User Administrator + Privileged Role Administrator](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference) roles over the Tenant

  If the Entra roles aren't available to you, ask your Entra administrator to run `make setup` on your behalf.

- for the subsequent deployment phase (deploying from local machine):
  - Azure [Owner + Storage Blob Data Owner + Key Vault Administrator](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) roles over the Subscription



## Part 2: Set up the Open TRE in Visual Studio Code

The Open TRE deployment process uses a [Dev Container](https://code.visualstudio.com/docs/devcontainers/containers) - a self contained development environment - within Visual Studio Code.  Follow the steps below to set up your Dev Container:

1. Clone the [Open TRE GitHub repo](https://github.com/jonnyry/OpenTRE) to your local machine.

   For GitHub Desktop, visit the Open TRE repo, click Code and then 'Open with GitHub Desktop':

   ![VS Code open in container prompt](images/github-clone-in-desktop.png?width=350)

2. Open the cloned directory in VS Code.

3. The following prompt will show, typically in the bottom right corner, click 'Reopen in Container':

   ![VS Code open in container prompt](images/vscode-open-in-container.png?width=450)

4. Click the 'Trust Folder & Continue' prompt and the [Dev Container](https://code.visualstudio.com/docs/devcontainers/containers) will be built:

   ![VS Code trust folder prompt](images/vscode-trust-folder.png?width=450)

5. The Dev Container will take several minutes to build.  Once the Dev Container is built the explorer pane will show the project is opened in a Dev Container:   

   ![VS Code explorer pane](images/vscode-explorer-pane.png?width=300)

## Part 3: Choose an identifier for your Open TRE instance

Choose an `opentreid` for your Open TRE instance:

 - It must be between 3 and 12 lowercase alphanumeric characters long
 - It must be globally unique
 - If you are planning to deploy multiple Open TRE instances, use a separate identifier for each, for example: `mytredev`, `mytreprod`

The `opentreid` is used to construct most Azure resource names, such as resource groups and storage accounts, and the default Open TRE default URL.

## Part 4: Set up your Open TRE `config.yaml`

1. Open `config/config.sample.yaml` and then save it as `config.yaml` to create your own copy.

   ![VS Code config.yaml](images/vscode-config-yaml.png?width=800)

2. Fill in mandatory values marked `__REPLACE__`:

   | config variable | description |
   |-----|-----|
   | `opentreid` | Short identifier for this Open TRE instance. Must be lowercase alphanumeric only - no hyphens, underscores, or spaces.  |
   | `azure_tenant_id` | [Microsoft Entra Tenant ID](https://learn.microsoft.com/en-us/azure/azure-portal/get-subscription-tenant-id) |
   | `azure_subscription_id` | [Azure Subscription ID](https://learn.microsoft.com/en-us/azure/azure-portal/get-subscription-tenant-id) |
   | `azure_location` | [Azure region](https://learn.microsoft.com/en-us/azure/reliability/regions-list) for resource deployment (e.g. `uksouth`, `eastus`) |

3. *(skip this step if your user account has the pre-requisite Entra roles)*

   If your user account do not hold Entra roles, and an Entra administrator will run `make setup` in the next section on your behalf -
   
   Please fill in the `deployer.local` field, to be your users UPN:

   | config variable | description |
   |-----|-----|
   | `deploying_user_upn` | User Principal Name of the deploying user. Only required when the deploying user is different from the user (e.g. an Entra administrator) that will run `make setup`, otherwise leave blank. To determine your UPN please run `az ad signed-in-user show`.  |


## Part 5: Run `make setup`

1. Open a Dev Container terminal:

   From the VS Code menu, choose 'Terminal', then 'New Terminal'.

2. At the Dev Container terminal, run:

   ```
   az login
   ```

   Ensure you have selected the subscription you wish to deploy to.

3. Then run:

   ```
   make setup
   ```

   ![VS Code terminal running make setup](images/vscode-make-setup.png?width=800)




> **Note** `make setup` is an initial bootstrap step, before running the Open TRE deployment.  It performs the following actions:
>
> - generates an application manifest file `config/manifest.generated.env`, used by subquent deployment steps
> - creates application Entra identities and groups for your Open TRE instance
> - ensures the deploying user's account has permissions for deployment from the local machine

## Part 6: Deploy Open TRE

1. From the Dev Container terminal, run:

   ```
   make all
   ```

   ![VS Code terminal running make all](images/vscode-make-all.png?width=700)

2. This will take roughly an hour, so now's a good time for a break or cup of tea or coffee.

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


## Part 7: Set yourself up an Open TRE administrator

1. From the Entra portal, go to 'Enterprise Applications', and search for 'opentreid API' where opentreid is your chosen Open TRE identifier:

   ![Entra Enterprise Applications](images/entra-enterprise-applications.png?width=500)

2. Open the Enterprise Application and click 'Add user/group':

   ![Entra API application](images/entra-api-application.png?width=500)

3. Select your user and choose the 'TRE Administrators' role:

   ![Entra application add user screen](images/entra-application-add-user.png?width=500)

## Part 8: Log in to Open TRE

1. Visit the Open TRE portal and log in with your user account:

   ![Open TRE portal first login](images/opentre-first-login.png?width=700)

2. Your Open TRE instance is now ready for workspace creation. 

Opem TRE is now deployed! Please see the [user guide]() on creating workspaces, VMs and other services. 
