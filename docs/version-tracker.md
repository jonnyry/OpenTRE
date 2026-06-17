# OpenTRE Version Tracker

Track pinned versions of all components across the project.

## Dev Container

| Component | Version | Source | Notes |
|-----------|---------|--------|-------|
| Python (base image) | 3.14 | `mcr.microsoft.com/vscode/devcontainers/python:dev-3.14-trixie` | Debian Trixie variant |
| Azure CLI | 2.87.0 | APT (`packages.microsoft.com/repos/azure-cli`) | Pinned via `AZ_VER` ARG |
| Bicep     | 0.44.1  | | |