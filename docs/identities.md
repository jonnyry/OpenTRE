# Identities

| name                       | type                  | given to                     | can access        | with role |
|----------------------------|-----------------------|------------------------------|-------------------|-----------|
| id-opentre-dev-github      | UMI + OIDC federation | GitHub public runner         | rg-opentre-deploy | Owner     |
| id-opentre-dev-deploy      | UMI                   | GitHub self hosted runner VM | rg-opentre-core   | Owner     |
| id-opentre-dev-application | UMI                   | Open TRE app                 | *                 | ?         |

# identities to work out

What are these? Can they be eliminated? Where are they created? Do we need the secret anymore?

- Passed to API:
  - api_client_id
  - api_client_secret
