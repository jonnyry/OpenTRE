#!/usr/bin/env python3
"""
cost_pricing.py
Queries the public Azure Retail Prices API (prices.azure.com) for the SKUs
used by OpenTRE's configurable resources (see config/schema/schema.yaml) plus
the fixed-SKU resources that make up a standard deployment, and writes the
result to a self-contained JSON file consumed by the cost estimator dashboard
(docs/static/cost-estimator.html).

Usage:
    python3 common/tools/cost_pricing.py [output.json]

Output defaults to docs/static/cost-estimator-prices.json alongside the repo.
Requires only the Python standard library (no pip installs needed).

Re-run periodically (e.g. weekly via `make cost-estimator`) to refresh prices -
this script always reflects Azure's current retail list prices at the time it
is run, not a snapshot baked into the dashboard's code.
"""

import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

DEFAULT_OUTPUT_PATH = "docs/static/cost-estimator-prices.json"

API_BASE = "https://prices.azure.com/api/retail/prices"

# Azure region slug -> human label shown in the dashboard's region picker.
REGIONS = [
    ("eastus", "United States (East US)"),
    ("westus", "United States (West US)"),
    ("uksouth", "United Kingdom (UK South)"),
    ("australiaeast", "Australia (Australia East)"),
    ("westeurope", "Europe (West Europe)"),
    ("centralindia", "India (Central India)"),
]

# Indicative FX rates applied to the USD prices returned by the API to derive
# EUR/GBP display figures. Azure's own localized price lists differ from a
# straight FX conversion; this is a documented approximation, not a live rate.
FX_PER_USD = {"USD": 1.0, "EUR": 0.92, "GBP": 0.79}

# config/schema/schema.yaml value -> Azure Retail Prices API skuName (which,
# inconsistently, has no space for B2/B3/P0v3 but does for P1/P2 v3)
APP_SERVICE_PLAN_SKUS = {
    "B2": "B2",
    "B3": "B3",
    "P0v3": "P0v3",
    "P1v3": "P1 v3",
    "P2v3": "P2 v3",
}
FIREWALL_SKUS = ["Basic", "Standard", "Premium"]
APP_GATEWAY_PRODUCTS = {
    "Standard_v2": "Application Gateway Standard v2",
    "WAF_v2": "Application Gateway WAF v2",
}
VM_SKUS = ["Standard_B1s", "Standard_B2s", "Standard_B2ms", "Standard_D2s_v5", "Standard_D4s_v5"]
POSTGRES_COMPUTE_SKUS = ["B1MS", "B2S", "B2MS", "B4MS"]
BASTION_SKUS = ["Basic", "Standard", "Premium"]


def http_get_json(url: str, retries: int = 4):
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"Accept": "application/json"})
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.load(resp)
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < retries - 1:
                retry_after = int(e.headers.get("Retry-After", "5"))
                print(f"  rate limited, waiting {retry_after}s...", file=sys.stderr)
                time.sleep(retry_after)
                continue
            raise
    raise RuntimeError(f"failed to fetch {url} after {retries} attempts")


def fetch_all(filter_expr: str):
    """Fetch every page of results for a $filter, always in USD."""
    params = {"$filter": filter_expr, "currencyCode": "USD"}
    url = f"{API_BASE}?{urllib.parse.urlencode(params)}"
    items = []
    while url:
        time.sleep(0.2)  # be polite to the shared public API
        data = http_get_json(url)
        items.extend(data.get("Items", []))
        url = data.get("NextPageLink")
    return items


def with_currencies(usd_price):
    if usd_price is None:
        return None
    return {ccy: round(usd_price * rate, 6) for ccy, rate in FX_PER_USD.items()}


def cheapest(items):
    return min((i["retailPrice"] for i in items), default=None)


def dearest(items):
    return max((i["retailPrice"] for i in items), default=None)


def fetch_region_prices(region_key: str) -> dict:
    print(f"Fetching prices for {region_key}...", file=sys.stderr)
    out = {}

    # App Service Plan (Linux) - used by core_app_service_plan_sku / airlock_app_service_plan_sku
    items = fetch_all(f"serviceName eq 'Azure App Service' and armRegionName eq '{region_key}'")
    plan = {}
    for config_value, retail_sku_name in APP_SERVICE_PLAN_SKUS.items():
        matches = [
            i for i in items
            if i["skuName"] == retail_sku_name and i["type"] == "Consumption" and "Linux" in i["productName"]
        ]
        plan[config_value] = cheapest(matches)
    out["app_service_plan"] = plan

    # Azure Firewall - fixed hourly deployment cost (excludes metered data processing)
    items = fetch_all(f"serviceName eq 'Azure Firewall' and armRegionName eq '{region_key}'")
    fw = {}
    for tier in FIREWALL_SKUS:
        matches = [
            i for i in items
            if i["skuName"] == tier and i["type"] == "Consumption" and i["meterName"] == f"{tier} Deployment"
        ]
        fw[tier] = cheapest(matches)
    out["firewall"] = fw

    # Application Gateway v2 / WAF v2 - fixed hourly cost (excludes capacity units / data processing)
    agw_items = fetch_all(f"serviceName eq 'Application Gateway' and armRegionName eq '{region_key}'")
    agw = {}
    for config_value, product_name in APP_GATEWAY_PRODUCTS.items():
        matches = [
            i for i in agw_items
            if i["productName"] == product_name and i["type"] == "Consumption"
            and i["meterName"] == "Standard Fixed Cost"
        ]
        agw[config_value] = cheapest(matches)
    out["app_gateway"] = agw

    # Basic Application Gateway (Small tier) - used for the short-lived, mostly-stopped
    # certificate-renewal gateway instance
    matches = [
        i for i in agw_items
        if i["productName"] == "Basic Application Gateway" and i["skuName"] == "Small"
        and i["type"] == "Consumption" and i["meterName"] == "Small Gateway"
    ]
    out["app_gateway_basic_small_hourly"] = cheapest(matches)

    # Resource Processor VMSS - Linux VM hourly rate for a curated set of common sizes
    sku_filter = " or ".join(f"armSkuName eq '{s}'" for s in VM_SKUS)
    items = fetch_all(
        f"serviceName eq 'Virtual Machines' and armRegionName eq '{region_key}' "
        f"and priceType eq 'Consumption' and ({sku_filter})"
    )
    vm = {}
    for sku in VM_SKUS:
        matches = [
            i for i in items
            if i["armSkuName"] == sku and "Windows" not in i["productName"]
            and "Spot" not in i["meterName"] and "Low Priority" not in i["meterName"]
        ]
        vm[sku] = cheapest(matches)
    out["vmss"] = vm

    # PostgreSQL Flexible Server, Burstable tier compute - used by postgres_sku
    items = fetch_all(
        f"serviceName eq 'Azure Database for PostgreSQL' and armRegionName eq '{region_key}' "
        f"and contains(productName,'Burstable BS Series Compute')"
    )
    pg = {}
    for sku in POSTGRES_COMPUTE_SKUS:
        matches = [i for i in items if i["skuName"].upper() == sku and i["type"] == "Consumption"]
        pg[f"B_Standard_{sku[0]}{sku[1:].lower()}"] = cheapest(matches)
    out["postgres_compute"] = pg

    # PostgreSQL Flexible Server storage, $/GB-month (applies across SKUs)
    items = fetch_all(
        f"serviceName eq 'Azure Database for PostgreSQL' and armRegionName eq '{region_key}' "
        f"and contains(productName,'Flexible Server Storage')"
    )
    matches = [i for i in items if i["meterName"] == "Storage Data Stored" and i["type"] == "Consumption"]
    out["postgres_storage_per_gb"] = cheapest(matches)

    # Azure Bastion - hourly gateway cost. "Developer" SKU has no dedicated retail
    # meter at time of writing (billed differently); treated as 0 with a caveat in the UI.
    items = fetch_all(f"serviceName eq 'Azure Bastion' and armRegionName eq '{region_key}'")
    bastion = {"Developer": 0.0}
    for tier in BASTION_SKUS:
        matches = [
            i for i in items
            if i["skuName"] == tier and i["type"] == "Consumption" and i["meterName"] == f"{tier} Gateway"
        ]
        bastion[tier] = cheapest(matches)
    out["bastion"] = bastion

    # Standard static Public IP, hourly
    items = fetch_all(
        f"serviceName eq 'Virtual Network' and armRegionName eq '{region_key}' "
        f"and meterName eq 'Standard IPv4 Static Public IP'"
    )
    matches = [i for i in items if i["type"] == "Consumption"]
    out["public_ip_standard_hourly"] = cheapest(matches)

    # Blob storage, $/GB-month, Hot tier, LRS and GRS (first-tier / <50TB rate)
    for redundancy, key in [("Hot LRS", "storage_lrs_per_gb"), ("Hot GRS", "storage_grs_per_gb")]:
        items = fetch_all(
            f"serviceName eq 'Storage' and armRegionName eq '{region_key}' "
            f"and productName eq 'General Block Blob v2' and skuName eq '{redundancy}'"
        )
        matches = [
            i for i in items
            if i["meterName"] == f"{redundancy} Data Stored" and i["type"] == "Consumption"
        ]
        out[key] = dearest(matches)  # first-tier price is the highest of the tiered rates

    # Azure Container Registry, Premium tier, fixed daily fee
    items = fetch_all(
        f"serviceName eq 'Container Registry' and armRegionName eq '{region_key}' and skuName eq 'Premium'"
    )
    matches = [i for i in items if i["meterName"] == "Premium Registry Unit" and i["type"] == "Consumption"]
    out["container_registry_premium_per_day"] = cheapest(matches)

    return out


def fetch_global_prices() -> dict:
    print("Fetching global (region-independent) prices...", file=sys.stderr)
    out = {}

    # Private Endpoint - flat global hourly rate regardless of region
    items = fetch_all(
        "serviceName eq 'Virtual Network' and armRegionName eq 'Global' "
        "and meterName eq 'Standard Private Endpoint'"
    )
    matches = [i for i in items if i["type"] == "Consumption"]
    out["private_endpoint_hourly"] = cheapest(matches)

    # Private DNS zone - flat global monthly hosting fee (first-tier rate, <25 zones)
    items = fetch_all("serviceName eq 'Azure DNS' and productName eq 'Azure DNS' and meterName eq 'Private Zone'")
    matches = [i for i in items if i["armRegionName"] == "" and i["type"] == "Consumption"]
    out["private_dns_zone_per_month"] = dearest(matches)

    return out


def apply_fx(node):
    """Recursively convert every numeric leaf into a {USD, EUR, GBP} dict."""
    if isinstance(node, dict):
        return {k: apply_fx(v) for k, v in node.items()}
    if isinstance(node, (int, float)):
        return with_currencies(node)
    return node


def main():
    out_path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(DEFAULT_OUTPUT_PATH)

    regions_out = {}
    for region_key, _label in REGIONS:
        regions_out[region_key] = fetch_region_prices(region_key)

    result = {
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "source": "Azure Retail Prices API (https://prices.azure.com/api/retail/prices)",
        "fx_note": "EUR/GBP are the USD retail price converted at an indicative fixed rate, not Azure's local price list.",
        "fx_rates_per_usd": FX_PER_USD,
        "regions": [{"key": k, "label": v} for k, v in REGIONS],
        "currencies": list(FX_PER_USD.keys()),
        "global": apply_fx(fetch_global_prices()),
        "by_region": {k: apply_fx(v) for k, v in regions_out.items()},
    }

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(result, indent=2) + "\n")
    print(f"Wrote {out_path}", file=sys.stderr)


if __name__ == "__main__":
    main()
