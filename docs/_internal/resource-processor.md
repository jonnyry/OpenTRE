# Resource Processor

The resource processor (RP) is a Python service that mediates between the API and the template containers. It listens on an Azure Service Bus queue for resource requests, invokes the appropriate Docker template container, and reports results back to the API via a second queue.

## Service Bus Messages

### Inbound: API → RP

Queue: `SERVICE_BUS_RESOURCE_REQUEST_QUEUE`
Session ID: `resource.id` (the resource UUID — serialises deployments of the same resource)

```json
{
  "operationId": "<UUID>",
  "stepId":      "<string>",
  "action":      "install|upgrade|uninstall|<custom>",
  "id":          "<resource UUID>",
  "name":        "workspace-base",
  "version":     "0.5.0",
  "parameters":  { "display_name": "My WS", "description": "..." },

  // workspace services only:
  "workspaceId": "<UUID>",

  // user resources also get:
  "ownerId":                   "<UUID>",
  "parentWorkspaceServiceId":  "<UUID>"
}
```

`name` and `version` together identify the Docker image to run:
```
${REGISTRY_SERVER}/opentre/templates/${name}:${version}
```

`parameters` contains the values the user entered in the UI, stored as `resource.properties` in Cosmos DB. The RP injects them into the container as `TRE_PARAM_*` environment variables.

The UI form itself is rendered from the template's `template_schema.json`, which is registered in Cosmos DB as a `ResourceTemplate` document. The `parameters` field in the SB message is those user-supplied values — not the schema.

### Outbound: RP → API

Queue: `SERVICE_BUS_DEPLOYMENT_STATUS_UPDATE_QUEUE`
Session ID: `operationId`

The RP sends two messages per action — one at the start and one at the end.

```json
{
  "operationId": "<UUID>",
  "stepId":      "<string>",
  "id":          "<resource UUID>",
  "status":      "<status string>",
  "message":     "<resource-id>: <human-readable message>",
  "outputs":     []
}
```

`outputs` is only populated on the final (success) message:

```json
"outputs": [
  { "name": "vnet_address_space", "value": "10.0.1.0/24", "type": "string" },
  { "name": "is_active",          "value": true,           "type": "boolean" }
]
```

The API merges outputs into the resource's `properties` document in Cosmos DB.

## Status Strings

| Action      | In-progress          | Success              | Failure                 |
|-------------|----------------------|----------------------|-------------------------|
| `install`   | `deploying`          | `deployed`           | `deployment_failed`     |
| `uninstall` | `deleting`           | `deleted`            | `deleting_failed`       |
| `upgrade`   | `updating`           | `updated`            | `updating_failed`       |
| (custom)    | `invoking_action`    | `action_succeeded`   | `action_failed`         |

## Multi-step Operations

An operation can have multiple steps (e.g. deploying a workspace service also patches the parent workspace). The API sends each step sequentially — it only sends the next step after receiving a success status for the current one. The RP processes one step at a time and does not need to know about the overall pipeline structure.

## Process Model

The RP spawns `NUMBER_PROCESSES` (default: 1) worker processes. Each process independently connects to Service Bus and competes for sessions. Session-based ordering ensures that messages for the same resource are always processed by the same process in order.

A separate HTTP server process runs alongside the workers to serve the health check endpoint on port 8080.
