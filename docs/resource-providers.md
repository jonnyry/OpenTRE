# Azure resource providers

## Required

- `Microsoft.App`
- `Microsoft.OperationalInsights`


## Register

```
az provider register --wait --namespace Microsoft.App
az provider register --wait --namespace Microsoft.OperationalInsights
az feature register --name EncryptionAtHost --namespace Microsoft.Compute && az provider register --wait --namespace Microsoft.Compute
```

## Unregister

```
az provider unregister --wait --namespace Microsoft.App
az provider unregister --wait --namespace Microsoft.OperationalInsights
az feature unregister --name EncryptionAtHost --namespace Microsoft.Compute && az provider register --wait --namespace Microsoft.Compute
```


