# TODO - !!!!!!!

items removed from quick start guide below -


## Part 3: Determine your deployment method

Open TRE can be deployed:

- From your local machine via `make` commands within the Dev Container

- Or via GitHub Actions (CI/CD)

You may switch between them, for example if you initially deploy using `make` commands, you may run subsequent upgrades via GitHub Actions.

If you decide to use local `make` commands now, you can set up GitHub Actions at a later date.

### Part 3b: Preparing for GitHub Actions deployment - forking the Open TRE repository

*(skip this sub section if you are deploying from your local machine)*

If you wish to deploy via GitHub Actions, please [fork](https://docs.github.com/en/pull-requests/how-tos/work-with-forks/fork-a-repo) the [Open TRE repository](https://github.com/jonnyry/OpenTRE) into your account:


   ![GitHub fork repository buttons](images/github-fork-buttons.png?width=400)

This may be a organisation or personal GitHub account, determine the destination account by setting the Owner:

   ![GitHub create fork screen](images/github-create-fork.png?width=600)

Also set up an [environment](https://docs.github.com/en/actions/concepts/workflows-and-actions/deployment-environments) under the repository, e.g. `test`

   ![GitHub create new environment](images/github-new-environment.png?width=600)




   a. Deploying via GitHub Actions -
      
      Please also fill in the `deployer.github_actions` fields:

    | config variable | description |
    |-----|-----|
    | `github_owner` | GitHub username, or the name of your GitHub organization, of where you have forked the Open TRE repository to.  |
    | `github_repo` | Name of the GitHub repository fork. |
    | `github_env` | GitHub environment name, under your repository.


4. If you are deploying from GitHub Actions, also run:

   ```
   gh auth login
   ```

   and login with your GitHub account.
