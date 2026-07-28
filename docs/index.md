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
- a Microsoft account with access:
  - access to the Tenant
  - Either Entra [Global Administrator role](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference), or (Application Administrator or Cloud Application Administrator) + Groups Administrator) role over the tenant
  - [Owner role](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles) over the Azure subscription

Optionally if you wish to deploy from GitHub Actions:

- a GitHub account
- [TBD]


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


### Part 2: Set up your Open TRE config 

