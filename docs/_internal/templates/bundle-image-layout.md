# Bundle image directory layout

Where files from the base image and a leaf template image live inside the final container.

## One root: `/template`

Everything — base-provided and leaf-provided — lives under a single namespace.

```
/template/
├── base/                          ← from base image
│   ├── entrypoint.sh
│   └── common.sh
├── template.yaml                   ← from leaf template (manifest)
├── scripts/                        ← from leaf template
│   ├── install.sh
│   ├── upgrade.sh
│   ├── uninstall.sh
│   └── helpers/
│       └── update_redirect_urls.sh
├── terraform/                      ← from leaf template
│   └── *.tf
└── outputs/                        ← written at runtime, read back by the caller
    └── outputs.json
```

## Base image

```dockerfile
COPY base/ /template/base/
ENTRYPOINT ["/template/base/entrypoint.sh"]
```

## Leaf template

```dockerfile
FROM ${BASE_IMAGE}:${BASE_IMAGE_VER}
COPY template.yaml /template/template.yaml
COPY scripts/ /template/scripts/
COPY terraform/ /template/terraform/
```

## Why this shape

- **No `BUNDLE_DIR` env var at all.** Everything is a fixed, known path (`/template/scripts/...`,
  `/template/terraform`), so there's nothing to configure or get out of sync. The one real use case
  for a configurable path — local dev bind-mounting a template source over the image without
  rebuilding — still works fine with a fixed path: bind-mount to `/template` directly. An env var
  indirection wasn't buying anything.
- **`base/` (not `lib/`) for the base image's own files** — avoids a real, plausible collision: a
  leaf template's own Terraform module structure or shared bash helpers might reasonably want a
  `lib/` of its own, which would collide with a base-image directory of the same name. `base/` is
  unambiguous about ownership in a way `lib` isn't.
- **`terraform/` stays fully spelled out**, not abbreviated to `tf/` — no constraint forces the
  abbreviation once the base image's scripts are written to match this layout rather than the other
  way around.
- **`template.yaml` isn't special-cased at the real filesystem root** — it sits alongside
  `scripts/`/`terraform/` under the same `/template/` namespace as everything else about the bundle.
- **Outputs join the same namespace** (`/template/outputs/outputs.json`) instead of a separate mount
  point disconnected from everything else — one mental model: the bundle's entire world is
  `/template`.

## Follow-on implication

This layout means the resource processor's container invocation needs to point at these paths to
match — e.g. reading the manifest from `/template/template.yaml` instead of `/template.yaml`, and
mounting outputs at `/template/outputs` instead of `/outputs`. That's a change to make on the
consumer side, not a constraint that shaped this layout.
