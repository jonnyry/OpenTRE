# Options for database patching

1. Give API admin permissions, patch at API startup

2. Give API admin permissions, patch at API startup, switch to app user after patching

3. Patch as part of standard deployment run, open Postgres firewall to runner IP

4. Use ARM deployment scripts in a VNET injected environment to patch

5. Use container app jobs in a VNET injected environment to patch

6. Switch to GitHub private runners

7. Switch azure app service (for the API) to Azure Container Apps then re-use Container Apps to run a dbpatcher container
