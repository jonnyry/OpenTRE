# Bundle image directory layout

Where files from the base image and a leaf template image live inside the final container.

## Base image (`templates/base-template`) owns `/opt/tre/lib/`

```
/opt/tre/lib/entrypoint.sh    ← ENTRYPOINT, dispatches to $BUNDLE_DIR/scripts/$ACTION.sh
/opt/tre/lib/common.sh        ← sourced by every action script (az_login, tf_init, tf_capture_outputs)
/usr/bin/az, /usr/bin/tofu    ← already on PATH via apt install, unchanged
```

`/opt` is the FHS-correct spot for add-on software that isn't OS-managed. Namespacing under `tre/`
means nothing a leaf template copies in can ever collide with it.

```dockerfile
COPY lib/ /opt/tre/lib/
ENTRYPOINT ["/opt/tre/lib/entrypoint.sh"]
```

Use the explicit path in `ENTRYPOINT`, not a bare command name — a bare name resolves via `PATH`,
and `/opt/tre/lib` isn't on it.

## Leaf template (e.g. `templates/workspaces/base`) owns `/template.yaml` + `/bundle/`

```
/template.yaml                          ← manifest; template_runner.py reads it from image root
/bundle/scripts/install.sh
/bundle/scripts/upgrade.sh
/bundle/scripts/uninstall.sh
/bundle/scripts/helpers/update_redirect_urls.sh
/bundle/tf/*.tf
```

```dockerfile
ARG BASE_IMAGE
ARG BASE_IMAGE_VER
FROM ${BASE_IMAGE}:${BASE_IMAGE_VER}

COPY template.yaml /template.yaml
COPY scripts/ /bundle/scripts/
COPY tf/ /bundle/tf/
```

No `ENV BUNDLE_DIR` override needed — `/bundle` is already `entrypoint.sh`'s built-in default, so
the leaf Dockerfile doesn't need to know or set anything about it.

Source tree mirrors this 1:1:

```
templates/workspaces/base/
├── template.yaml
├── scripts/        (renamed from actions/)
│   ├── install.sh
│   ├── upgrade.sh
│   ├── uninstall.sh
│   └── helpers/update_redirect_urls.sh
└── tf/             (renamed from terraform/)
    └── *.tf
```

Summary: base image = generic dispatcher + tooling under `/opt/tre/lib`; leaf image = manifest at
root + content under `/bundle`. Nothing else touches either namespace.
