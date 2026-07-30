1. Swap Terraform for OpenTofu [DONE]

-------------------------------------------------------

2. Remove Porter & Mongo Cosmos [IN PROGRESS]

- Porter is essentially EOL & more hassle than its worth
- new template bundle design to work with plain Docker
- rewrite of resource processor to support new design
- one step in allowing us to drop Cosmos

-------------------------------------------------------
3. Upgrade all packages + create dependency report [IN PROGRESS]

Many packages out of date

-------------------------------------------------------
4. Switch app DB from Cosmos to Postgres

Removes Cosmos altogether, plus gives a foundation for the Service Bus removal

-------------------------------------------------------
5. Migrate Airlock off Service Bus, use storage queues 

These don't require exact queue ordering to function

-------------------------------------------------------
6. Migrate remaining Service Bus queues to Postgres

Remove Service Bus altogether ($$$)

-------------------------------------------------------
7. Ensure single network entrypoint for Guacamole
 
Allows WAF to be deployed at network ingress point

-------------------------------------------------------
8. Airlock redesign

- Reduce the number of storage accounts used per workspace.
- Does the airlock need its own App Service Plan?

-------------------------------------------------------
9. Add Guacamole Copy and Paste audit
