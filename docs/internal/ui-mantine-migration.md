# Rebrand the UI off Fluent UI / Microsoft look, onto Mantine

## Context

This repo is a fork of Microsoft's Azure TRE. The product has already been partly renamed at the config level ("Open TRE" in `config.source.json`), but the UI (`ui/app`) is still 100% Microsoft Fluent UI v8 (`@fluentui/react`) — 73 of 83 `.tsx` files import it, using 65 distinct Fluent components, plus `@rjsf/fluent-ui` for schema-driven forms and `@fluentui/react-file-type-icons` for file icons. The goal is for the product to look and feel independent of Microsoft, not just functionally forked from it.

The owner is not a React developer and won't review the code — verification has to happen by looking at the running app. They're fine with one large migration pass rather than incremental review gates, and fine with the new UI eventually overwriting the old one at deploy time (no need for both to run in production simultaneously). Deployment today is a static SPA build (`ui/build-ui.sh`) uploaded to Azure Blob Storage — no Docker/container involved — driven by a Makefile target (`build-ui`) and referenced by `.github/workflows/lint.yml` (`working-directory: ui/app`, eslint + tsc jobs). All of that hardcodes the path `ui/app`.

**Deliverable of this task**: a new sibling app at `ui/ui-new` — a full rewrite of the UI on Mantine with a non-Microsoft visual identity — that the user can run and review locally. `ui/app` is left untouched and still deployable throughout. Repointing the Makefile/CI/build script to `ui/ui-new` (or renaming directories) at cutover time is a trivial follow-up, not part of this task.

**Security note**: this is a presentation-layer swap only. `@azure/msal-browser`/`@azure/msal-react` (token acquisition, redirect handling, token cache), `authConfig.ts`, the `MsalAuthenticationTemplate` auth wrapper, and the API-auth/roles code in `hooks/`/`contexts/` are all reused verbatim, not rewritten. Mantine is a UI component library and has no interaction with the auth stack, so this migration does not change the app's security architecture, auth flow, or attack surface.

## Approach

### 1. Scaffold `ui/ui-new`
Copy `ui/app` wholesale as the starting point (same Vite + TS + Vitest tooling, same `package.json` scripts: `start`/`build`/`serve`/`test`/`lint`/`typecheck`/`format`). Everything with no Fluent dependency is reused as-is: `models/`, `hooks/`, `store/`, `contexts/`, `authConfig.ts`, the `config.json`/`config.source.json` runtime-config mechanism, `test-utils/mockData.ts`. Only `components/`, styling, and a handful of root files (`App.tsx`, `index.tsx`, `styles.ts`, `App.scss`) change.

Dependency swap:
- Remove: `@fluentui/react`, `@fluentui/react-file-type-icons`, `@rjsf/fluent-ui`
- Add: `@mantine/core`, `@mantine/hooks`, `@mantine/notifications`, `@tabler/icons-react` (Mantine-idiomatic icon set, also covers file-type icons)
- Bump `@rjsf/core`, `@rjsf/utils`, `@rjsf/validator-ajv8` from v5 → v6 (required by `@rjsf/mantine`, the official Mantine theme package for react-jsonschema-form)

### 2. Brand kit (Claude-proposed default)
Since there's no existing brand direction, propose a small, coherent default in a single new `ui-new/src/theme.ts`:
- A neutral, non-Azure-blue color palette (primary + neutral grays + semantic success/warning/error/info), expressed as a Mantine theme (`colors`, `primaryColor`, `radius`, `shadows`)
- A clean sans-serif type choice via Mantine's `fontFamily`
- A simple SVG wordmark/icon to replace the Fluent `TestBeakerSolid` icon currently used as the logo mark in `TopNav.tsx` — keep it driven by `config.uiSiteName` as today
- This theme file becomes the one place to retune branding later

### 3. Replace app shell / providers
- `index.tsx`: swap Fluent's global `mergeStyles` injection for `<MantineProvider theme={theme}>` + `<Notifications />`
- `App.tsx`: swap the Fluent `Stack`-based root layout for Mantine's `AppShell`/`Stack`, and the logout screen's `MessageBar` for Mantine `Alert`

### 4. Component-by-component rewrite (single pass across all ~70 Fluent-touched files)
Apply this mapping consistently (established by inspecting current usage — `Stack` in 34 files, `PrimaryButton`/`Spinner`/`MessageBar`/`Dialog` in 10-19 files each, etc.):

| Fluent | Mantine |
|---|---|
| `Stack`, `Stack.Item` | `Group` / `Stack` |
| `PrimaryButton`/`DefaultButton`/`IconButton`/`CommandBarButton` | `Button`/`ActionIcon` variants |
| `MessageBar` | `Alert` |
| `Dialog`/`DialogFooter` | `Modal` |
| `Panel` | `Drawer` |
| `Callout` | `Popover` |
| `TooltipHost` | `Tooltip` |
| `TextField` | `TextInput` |
| `CommandBar`/`ContextualMenu` | `Menu` |
| `ShimmeredDetailsList` (in `ResourceBody`, `RequestsList`, `WorkspaceUsers`, `AirlockRequestFilesSection`, `Airlock`, `AirlockNewRequest`, `AirlockViewRequest`) | Mantine `Table` + `Skeleton` |
| `DocumentCard` (Airlock file previews) | `Card` |
| `Pivot`/`PivotItem` (`ResourceBody`, `AirlockRequestFilesSection`) | `Tabs` |
| `Persona` | `Avatar` |
| `Shimmer` | `Skeleton` |
| `Icon` + `iconName` strings (incl. `resourceTemplate.ts`'s `getActionIcon`, which returns Fluent icon names like `"Play"`/`"Stop"`) | `@tabler/icons-react` components |
| `getTheme()`/`mergeStyles`/`mergeStyleSets`/`DefaultPalette` (in `styles.ts` and inline per-component, e.g. `ResourceCard.tsx`) | Mantine theme tokens + `style`/`sx` props; reimplement `successButtonStyles`/`destructiveButtonStyles` as `Button` `color` props |

`App.scss`'s Fluent-grid overrides (`.ms-Grid-col`, tied to `@rjsf/fluent-ui`'s layout) get dropped — `@rjsf/mantine` lays out forms natively; verify visually and restyle only what's actually needed.

`ResourceForm.tsx`'s form usage is already isolated to one `Form` import — swap `@rjsf/fluent-ui` → `@rjsf/mantine` here.

### 5. Tests
Rewrite `test-utils/fluentui-mocks.tsx` (currently fakes `Stack`, `PanelType`, `MessageBarType`, etc.) into Mantine-appropriate mocks or remove mocking where Mantine's simpler DOM output makes it unnecessary. Update the ~40 `*.test.tsx` files that reference the old mocks/component names. `mockData.ts` needs no changes (models are untouched).

### 6. Local visual verification without Azure infra
The app currently hard-requires MSAL login (`MsalAuthenticationTemplate`) and a live TRE API to render anything — there's no existing mock/demo mode or Storybook. Add a dev-only bypass: an env flag (e.g. `VITE_MOCK_MODE`) checked in `App.tsx`/`index.tsx` that skips `MsalAuthenticationTemplate` and feeds `test-utils/mockData.ts` fixtures straight into the Redux store/contexts. This lets `npm start` show the real dashboard/resource cards/panels with fake data, no Azure tenant or backend needed — this is what makes it possible for Claude to actually drive the app and show screenshots, and for the owner to independently look at it themselves.

## Verification
1. `npm run typecheck`, `npm run lint`, `npm test` in `ui/ui-new` all pass.
2. Run the dev server in mock mode and drive it through the `run` skill: root dashboard, create-resource flow (`SelectTemplate` → `ResourceForm`/rjsf), a resource detail page (`ResourceHeader`/`ResourceBody` tabs), the notifications panel, an Airlock request list + detail, and the workspace users page.
3. Screenshot each and report back for sign-off before anything is considered done — since the code isn't being reviewed directly, the running app is the acceptance test.

## Cutover (not part of this task)
When satisfied, either rename `ui/app` ↔ `ui/ui-new`, or repoint the three places that hardcode `ui/app`: `Makefile`'s `build-ui` target, `ui/build-ui.sh`'s working directory, and the two jobs in `.github/workflows/lint.yml`.
