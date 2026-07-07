# Bundle image directory layout

Where files from the base image and a leaf template image live inside the final container.

## One root: `/tre`

Everything — base-provided and leaf-provided — lives under a single namespace. No `/opt`, no bare
root files, no separate `/bundle`.

```
/tre/
├── lib/                          ← from base image
│   ├── entrypoint.sh
│   └── common.sh
├── template.yaml                 ← from leaf template (manifest)
├── scripts/                      ← from leaf template
│   ├── install.sh
│   ├── upgrade.sh
│   ├── uninstall.sh
│   └── helpers/
│       └── update_redirect_urls.sh
├── terraform/                    ← from leaf template
│   └── *.tf
└── outputs/                      ← written at runtime, read back by the caller
    └── outputs.json
```

## Base image

```dockerfile
COPY lib/ /tre/lib/
ENTRYPOINT ["/tre/lib/entrypoint.sh"]
```

## Leaf template

```dockerfile
FROM ${BASE_IMAGE}:${BASE_IMAGE_VER}
COPY template.yaml /tre/template.yaml
COPY scripts/ /tre/scripts/
COPY terraform/ /tre/terraform/
```

## Why this is simpler

- **No `BUNDLE_DIR` env var at all.** Everything is a fixed, known path (`/tre/scripts/...`,
  `/tre/terraform`), so there's nothing to configure or get out of sync. The one real use case for a
  configurable path — local dev bind-mounting a template source over the image without rebuilding —
  still works fine with a fixed path: bind-mount to `/tre` directly. An env var indirection wasn't
  buying anything.
- **`terraform/` stays fully spelled out**, not abbreviated to `tf/` — that abbreviation only
  existed to match a pre-existing hardcoded string elsewhere, which isn't a constraint here.
- **`template.yaml` isn't special-cased at the real filesystem root** — it sits alongside
  `scripts/`/`terraform/` under the same `/tre/` namespace as everything else about the bundle,
  rather than being the one file that lives somewhere different from its siblings.
- **Outputs join the same namespace** (`/tre/outputs/outputs.json`) instead of a separate `/outputs`
  mount point disconnected from everything else — one mental model: the bundle's entire world is
  `/tre`.

## Follow-on implication

This layout means the resource processor's container invocation needs to point at these paths to
match — e.g. reading the manifest from `/tre/template.yaml` instead of `/template.yaml`, and mounting
outputs at `/tre/outputs` instead of `/outputs`. That's a change to make on the consumer side, not a
constraint that shaped this layout.
