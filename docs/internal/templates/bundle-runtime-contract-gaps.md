# Bundle runtime contract: current gaps between code paths

Snapshot investigation prompted by working out the directory structure and `Dockerfile` for
`templates/workspaces/base`. Two earlier design docs already cover this ground —
[`DOCKER_BUNDLE_REDESIGN.md`](DOCKER_BUNDLE_REDESIGN.md) and
[`bundle-schema-contract.md`](bundle-schema-contract.md) — but the code that actually exists today
implements pieces of *both*, inconsistently, and has also drifted from each. This doc records what's
actually on disk right now, not a new design.

## The three things that need to agree

1. **`services/resource-processor/libraries/template_runner.py`** — the real, currently-working
   caller. It's the one piece that actually runs today, so it's the strongest signal for "what's
   true," even where it disagrees with either design doc.
2. **`templates/base-template/lib/entrypoint.sh` + `common.sh`** — the shared base image's generic
   dispatch logic, written to match `DOCKER_BUNDLE_REDESIGN.md`.
3. **`templates/workspaces/base/`** — a concrete leaf template: `Dockerfile`, `template.yaml`,
   `actions/*.sh`, `terraform/*.tf`. `template.yaml` follows `bundle-schema-contract.md`'s
   `source:`-grouped draft; the rest doesn't consistently follow either doc.

## Confirmed mismatches

### 1. Action name: env var vs CLI arg

- `entrypoint.sh:4`: `ACTION="${1:-install}"` — reads the action from the first CLI argument.
- `template_runner.py:96-101` (`_run_container`): runs
  `docker run --rm -v ... -e ACTION=<action> ... <image>` — **no CLI argument is ever passed**, only
  the `ACTION` env var (set in `_build_env`, `template_runner.py:108`).
- As written, `entrypoint.sh` would always fall through to the `install` default regardless of the
  real action. Needs `ACTION="${ACTION:-${1:-install}}"` or similar.

### 2. `template.yaml` location: image root vs `/template/`

- `template_runner.py:53` (`_read_template_params`): `docker run --entrypoint cat <image>
  /template.yaml` — expects the file at the container **root**.
- `templates/workspaces/base/Dockerfile:6`: `COPY . /template/` — puts it at `/template/template.yaml`
  instead. The `cat` call would fail to find it.

### 3. Bundle content directory names don't match what's hardcoded downstream

- `entrypoint.sh:8`: `exec "${BUNDLE_DIR}/scripts/${ACTION}.sh"` (default `BUNDLE_DIR=/bundle`).
- `common.sh:17` (`tf_init`): `terraform -chdir="${BUNDLE_DIR}/tf" init ...`.
- Actual directories in `templates/workspaces/base/`: `actions/` (not `scripts/`), `terraform/` (not
  `tf/`). Nothing sets `BUNDLE_DIR`, and the `Dockerfile` copies everything to `/template/`, not
  `/bundle/`.
- `template.yaml:47-53` already declares the *intended* name — `script: scripts/install.sh` — so
  `actions/` just hasn't been renamed to `scripts/` yet to match its own manifest.

### 4. Outputs path: `/tre/outputs` vs `/outputs`

- `common.sh:26-29` (`tf_capture_outputs`): writes to `/tre/outputs/outputs.json`.
- `template_runner.py:98,147` (`_run_container` / `_read_outputs`): mounts the host outputs dir at
  `/outputs` and reads `/outputs/outputs.json`.
- One side needs to change. Recommend fixing `common.sh` to match `template_runner.py`, since the
  latter is real working code.

### 5. `TRE_PARAM_` prefix convention is dead

- `common.sh` references `${TRE_PARAM_TRE_ID}`, `${TRE_PARAM_TFSTATE_RESOURCE_GROUP_NAME}`, etc. —
  the `DOCKER_BUNDLE_REDESIGN.md` convention (`TRE_PARAM_<NAME_UPPER>`).
- `template_runner.py:107-111` (`_build_env`) sets env vars as plain `<NAME_UPPER>` — **no
  `TRE_PARAM_` prefix at all**. Every `TRE_PARAM_*` reference in `common.sh` would currently resolve
  to an empty/unset variable when actually invoked.

### 6. Parameter schema: `template.yaml`'s `inputs:`/`source:` vs `template_runner.py`'s flat list

- `template.yaml:8-39` uses the `bundle-schema-contract.md`-style nested `inputs: - source: tre /
  names: [...]` structure.
- `template_runner.py:59-60` (`_read_template_params`) does `data.get("parameters", [])` expecting a
  **flat** list of `{"name": ...}` — there is no top-level `parameters:` key in `template.yaml` at
  all, so this currently always returns an empty list. No user/tre parameters ever reach the
  container as env vars beyond `ACTION`.
- This is the largest open gap and probably deserves its own decision separate from the
  directory-structure fixes below — `bundle-schema-contract.md` gaps #1–#6 (required/default
  handling, output-reporting mechanism, etc.) are still unresolved regardless of which shape wins.

## Proposed reconciled layout (fixes #1-4, not #5-6)

```
templates/workspaces/base/
├── template.yaml           → COPY'd to /template.yaml (container root)
├── scripts/                → renamed from actions/
│   ├── install.sh
│   ├── upgrade.sh
│   ├── uninstall.sh
│   └── helpers/update_redirect_urls.sh
└── tf/                     → renamed from terraform/
    └── *.tf
```

```dockerfile
ARG BASE_IMAGE
ARG BASE_IMAGE_VER
FROM ${BASE_IMAGE}:${BASE_IMAGE_VER}

ENV BUNDLE_DIR=/bundle

COPY template.yaml /template.yaml
COPY scripts/ /bundle/scripts/
COPY tf/ /bundle/tf/
```

Plus:
- `entrypoint.sh`: read `ACTION` from env first, arg as fallback.
- `common.sh`: `tf_capture_outputs` writes to `/outputs/outputs.json`, and every `TRE_PARAM_*`
  reference either drops the prefix or `template_runner.py` gains one — pick one, don't leave both.

## Open decision

Items #5 and #6 are bigger than a rename — they're a live question of which generation of the
design (`DOCKER_BUNDLE_REDESIGN.md`'s flat `TRE_PARAM_`-prefixed list vs
`bundle-schema-contract.md`'s `source:`-grouped `inputs:`) `template_runner.py` should actually
implement, since it currently does neither fully. Worth resolving before writing real `scripts/*.sh`
against either convention.
