# Azure resource providers

## In a blank subscription

In a brand new subscription only the following resource providers are registered:

| Namespace                     | Policy           | State
|-------------------------------|----------------|----------
| Microsoft.ADHybridHealthService  | RegistrationFree |  Registered
| Microsoft.Authorization          | RegistrationFree  | Registered
| Microsoft.Billing                | RegistrationFree  | Registered
| Microsoft.ChangeSafety           | RegistrationFree  | Registered
| Microsoft.Commerce               | RegistrationFree  | Registered
| Microsoft.Consumption            | RegistrationFree  | Registered
| Microsoft.CostManagement         | RegistrationFree  | Registered
| Microsoft.Features               | RegistrationFree  | Registered
| Microsoft.MarketplaceOrdering    | RegistrationFree  | Registered
| Microsoft.Portal                 | RegistrationFree  | Registered
| Microsoft.ResourceGraph          | RegistrationFree  | Registered
| Microsoft.ResourceIntelligence   | RegistrationFree  | Registered
| Microsoft.ResourceNotifications  | RegistrationFree  | Registered
| Microsoft.Resources              | RegistrationFree  | Registered
| Microsoft.SerialConsole          | RegistrationFree  | Registered
| microsoft.support                | RegistrationFree  | Registered

## Required

- `Microsoft.App`
- `Microsoft.OperationalInsights`
- `Microsoft.Web`


## Register

```
az provider register --wait --namespace Microsoft.App
az provider register --wait --namespace Microsoft.OperationalInsights
az feature register --name EncryptionAtHost --namespace Microsoft.Compute && az provider register --wait --namespace Microsoft.Compute
az provider register --wait --namespace Microsoft.Web
```

## Unregister

```
az provider unregister --wait --namespace Microsoft.App
az provider unregister --wait --namespace Microsoft.OperationalInsights
az feature unregister --name EncryptionAtHost --namespace Microsoft.Compute && az provider register --wait --namespace Microsoft.Compute
az provider unregister --wait --namespace Microsoft.Web
```


