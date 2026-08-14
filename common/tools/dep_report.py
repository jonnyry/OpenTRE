#!/usr/bin/env python3
"""
dep_report.py
Scans the OpenTRE repository for dependency manifests, queries package registries
for the latest versions, and writes a self-contained static HTML report.

Usage:
    python3 common/dep_report.py [output.html]

Output defaults to common/dep_report.html alongside this script.
Requires only the Python standard library (no pip installs needed).
"""

import argparse
import gzip
import json
import re
import shutil
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional
import urllib.request
import xml.etree.ElementTree as ET

REPO_ROOT: Path  # set from CLI argument in main()
REPORT_TITLE = "Open TRE dependency report"
WORKERS = 15

# sections type used throughout: ecosystem → source-file → deps
Groups = dict[str, list["Dep"]]
Sections = dict[str, Groups]

# ── Data model ────────────────────────────────────────────────────────────────

@dataclass
class Dep:
    name: str
    specified: str    # raw version spec from the manifest (e.g. "^2.35.0", "==1.2.3")
    pinned: str       # concrete version number extracted from spec, or ""
    source: str       # relative path to manifest file (single file per Dep now)
    registry_id: str  # lookup key passed to the relevant registry function
    latest: str = ""
    status: str = "unknown"
    precision: int = 3  # significant version parts: 1=major, 2=major.minor, 3=full semver

# ── Version helpers ───────────────────────────────────────────────────────────

def extract_pinned(spec: str) -> str:
    """Return a concrete semver string from a version specifier, or ''.

    Handles: ==1.2.3  = 1.2.3  ^1.2.3  ~1.2.3  1.2.3
             ==2025.2 (2-part)  ==0.49b2 (pre-release)
    """
    spec = spec.strip()
    # Exact pin with 3-part semver: ==1.2.3 or = 1.2.3
    m = re.match(r'^={1,2}\s*v?([\d]+\.[\d]+\.[\d]+)', spec)
    if m:
        return m.group(1)
    # Exact pin with 2-part or pre-release: ==2025.2  ==0.49b2 → normalise to x.y.0
    m = re.match(r'^={1,2}\s*v?([\d]+\.[\d]+)', spec)
    if m:
        return m.group(1) + ".0"
    # npm caret/tilde or bare 3-part: ^1.2.3  ~1.2.3  1.2.3
    m = re.match(r'^[\^~]?v?([\d]+\.[\d]+\.[\d]+)', spec)
    if m:
        return m.group(1)
    return ""


def _semver(v: str) -> Optional[tuple]:
    """Parse a version string into a (major, minor, patch) tuple.

    Accepts 3-part (1.2.3), 2-part (2025.2 → 2025.2.0), and pre-release
    suffixes (0.64b0 → 0.64.0) for comparison purposes.
    """
    v = v.strip()
    m = re.match(r'^(\d+)\.(\d+)\.(\d+)', v)
    if m:
        return (int(m.group(1)), int(m.group(2)), int(m.group(3)))
    m = re.match(r'^(\d+)\.(\d+)', v)
    if m:
        return (int(m.group(1)), int(m.group(2)), 0)
    return None


def compare_versions(current: str, latest: str, precision: int = 3) -> str:
    if not current or not latest:
        return "unknown"
    cur, lat = _semver(current), _semver(latest)
    if not cur or not lat:
        return "unknown"
    if cur[0] < lat[0]:
        return "major"
    if cur[0] > lat[0] or precision == 1:
        return "up-to-date"
    if cur[1] < lat[1]:
        return "minor"
    if cur[1] > lat[1] or precision == 2:
        return "up-to-date"
    return "up-to-date" if cur[2] >= lat[2] else "patch"


def _rel(path: Path) -> str:
    return str(path.relative_to(REPO_ROOT))

# ── Parsers ───────────────────────────────────────────────────────────────────

def parse_requirements(path: Path) -> list[Dep]:
    deps = []
    for line in path.read_text().splitlines():
        line = line.split("#")[0].strip()
        if not line or line.startswith("-"):
            continue
        # (?:\[[^\]]*\])? swallows PEP 508 extras like [standard] or [format_nongpl]
        m = re.match(r'^([A-Za-z0-9_\-\.]+)(?:\[[^\]]*\])?\s*((?:[><=!~][^\s;,]+)?)', line)
        if not m:
            continue
        name, spec = m.group(1), m.group(2).strip()
        deps.append(Dep(name=name, specified=spec or "any",
                        pinned=extract_pinned(spec) if spec else "",
                        source=_rel(path), registry_id=name))
    return deps


def parse_package_json(pkg_path: Path) -> Groups:
    """Returns a Groups dict keyed by 'path [section]'."""
    data = json.loads(pkg_path.read_text())
    lock_path = pkg_path.parent / "package-lock.json"

    installed: dict[str, str] = {}
    if lock_path.exists():
        lock = json.loads(lock_path.read_text())
        for pkg_key, pkg_data in lock.get("packages", {}).items():
            if pkg_key.startswith("node_modules/"):
                installed[pkg_key[len("node_modules/"):]] = pkg_data.get("version", "")

    groups: Groups = {}
    for section in ("dependencies", "devDependencies"):
        key = f"{_rel(pkg_path)} [{section}]"
        groups[key] = [
            Dep(name=name, specified=spec,
                pinned=installed.get(name) or extract_pinned(spec),
                source=key, registry_id=name)
            for name, spec in data.get(section, {}).items()
        ]
    return groups


def _extract_block(content: str, keyword: str) -> Optional[str]:
    """Return the text inside the outermost braces of a `keyword { ... }` block."""
    m = re.search(rf'{keyword}\s*\{{', content)
    if not m:
        return None
    depth, i = 1, m.end()
    while i < len(content) and depth:
        if content[i] == "{":
            depth += 1
        elif content[i] == "}":
            depth -= 1
        i += 1
    return content[m.end():i - 1] if depth == 0 else None


def parse_providers_tf(path: Path) -> list[Dep]:
    """Parse a single providers.tf, returning terraform core + all declared providers."""
    content = path.read_text()
    r = _rel(path)
    deps = []

    is_opentofu = bool(shutil.which("tofu"))
    m = re.search(r'required_version\s*=\s*"([^"]+)"', content)
    if m:
        spec = m.group(1).strip()
        name = "opentofu" if is_opentofu else "terraform"
        rid = "__opentofu__" if is_opentofu else "__terraform__"
        deps.append(Dep(name=name, specified=spec, pinned=extract_pinned(spec),
                        source=r, registry_id=rid))

    block = _extract_block(content, "required_providers")
    if block:
        for pm in re.finditer(r'(\w+)\s*=\s*\{([^}]+)\}', block, re.DOTALL):
            attrs = pm.group(2)
            source_m = re.search(r'source\s*=\s*"([^"]+)"', attrs)
            version_m = re.search(r'version\s*=\s*"([^"]+)"', attrs)
            if not source_m:
                continue
            source_str = source_m.group(1)
            spec = version_m.group(1).strip() if version_m else ""
            deps.append(Dep(name=pm.group(1), specified=spec or "any",
                            pinned=extract_pinned(spec) if spec else "",
                            source=r, registry_id=source_str))
    return deps


# ── Maven (pom.xml) parsing ──────────────────────────────────────────────────

_MAVEN_PLUGIN_GROUP = "org.apache.maven.plugins"


def parse_pom_xml(path: Path) -> list[Dep]:
    """Parse a pom.xml, returning <dependencies> and <build> plugin versions."""
    r = _rel(path)
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as e:
        print(f"  warning: failed to parse {r}: {e}", file=sys.stderr)
        return []

    # POMs declare a default namespace (xmlns="http://maven.apache.org/POM/4.0.0"),
    # so every tag lookup needs it prefixed back on.
    ns = root.tag.split("}")[0] + "}" if root.tag.startswith("{") else ""

    def text(el: ET.Element, tag: str) -> str:
        child = el.find(f"{ns}{tag}")
        return child.text.strip() if child is not None and child.text else ""

    properties: dict[str, str] = {}
    properties_el = root.find(f"{ns}properties")
    if properties_el is not None:
        for prop in properties_el:
            properties[prop.tag[len(ns):]] = (prop.text or "").strip()

    def resolve(version: str) -> str:
        m = re.match(r'^\$\{([^}]+)\}$', version)
        return properties.get(m.group(1), "") if m else version

    deps: list[Dep] = []

    def collect(container: Optional[ET.Element], default_group: str = "") -> None:
        if container is None:
            return
        for item in container.findall(f"{ns}plugin") + container.findall(f"{ns}dependency"):
            artifact_id = text(item, "artifactId")
            if not artifact_id:
                continue
            group_id = text(item, "groupId") or default_group
            version = resolve(text(item, "version"))
            deps.append(Dep(
                name=f"{group_id}:{artifact_id}" if group_id else artifact_id,
                specified=version or "any",
                pinned=extract_pinned(f"=={version}") if version else "",
                source=r,
                registry_id=f"maven:{group_id}:{artifact_id}" if group_id else "",
            ))

    collect(root.find(f"{ns}dependencies"))
    build = root.find(f"{ns}build")
    if build is not None:
        collect(build.find(f"{ns}plugins"), default_group=_MAVEN_PLUGIN_GROUP)
        plugin_mgmt = build.find(f"{ns}pluginManagement")
        if plugin_mgmt is not None:
            collect(plugin_mgmt.find(f"{ns}plugins"), default_group=_MAVEN_PLUGIN_GROUP)

    return deps


# ── GitHub Actions parsing ───────────────────────────────────────────────────

def parse_workflows(workflow_dir: Path) -> Groups:
    """Parse .github/workflows/*.yml for pinned action references."""
    groups: Groups = {}
    paths = sorted(
        p for ext in ("*.yml", "*.yaml")
        for p in workflow_dir.glob(ext)
    )
    for path in paths:
        deps: list[Dep] = []
        seen: set[str] = set()
        for line in path.read_text().splitlines():
            m = re.search(r'uses:\s*([\w.\-]+/[\w.\-]+)@(\S+)', line)
            if not m:
                continue
            action = m.group(1)
            ref = m.group(2).split("#")[0].strip()  # strip inline comments
            if action in seen:
                continue
            seen.add(action)
            # SHA pins are immutable — no version to compare
            if re.match(r'^[0-9a-f]{7,40}$', ref):
                pinned, specified, precision = "", ref, 3   # SHA — genuinely unpinned
            else:
                ver = ref.lstrip('v')
                if re.match(r'^\d+$', ver):
                    pinned, precision = f"{ver}.0.0", 1     # @v4 — major only
                elif re.match(r'^\d+\.\d+$', ver):
                    pinned, precision = f"{ver}.0", 2       # @v0.3 — major.minor
                else:
                    pinned, precision = extract_pinned(f"=={ver}"), 3
                specified = ref
            deps.append(Dep(name=action, specified=specified, pinned=pinned,
                            source=_rel(path), registry_id=f"gh:{action}",
                            precision=precision))
        if deps:
            groups[_rel(path)] = deps
    return groups


# ── Dockerfile parsing ───────────────────────────────────────────────────────


def _clean_debian_version(v: str) -> str:
    """Extract semver from Debian-style strings like '5:29.5.2-1~debian.12~bookworm'."""
    v = v.strip().strip('"').strip("'")
    v = re.sub(r'^\d+:', '', v)
    m = re.match(r'^(\d+\.\d+\.\d+)', v)
    return m.group(1) if m else ""


def parse_dockerfile(path: Path) -> list[Dep]:
    content = path.read_text()
    r = _rel(path)

    # Strip comment lines before processing
    clean = '\n'.join(
        line for line in content.splitlines()
        if not line.strip().startswith('#')
    )

    # Collect ARG defaults
    args: dict[str, str] = {}
    for m in re.finditer(r'^ARG\s+([A-Z][A-Z0-9_]*)=(.+)', clean, re.MULTILINE):
        args[m.group(1)] = m.group(2).strip().strip('"').strip("'")

    # Flatten continuation lines for scanning RUN commands
    flat = re.sub(r'\\\n\s*', ' ', clean)

    deps: list[Dep] = []
    seen: set[str] = set()

    # 1. GitHub release downloads — infer repo and tool name from the curl URL
    # Tag prefix before the version is usually just "v" (v${VER}), but some repos
    # (e.g. lychee) disambiguate multi-binary releases with "toolname-v${VER}".
    for m in re.finditer(
        r'github\.com/([\w.\-]+/[\w.\-]+)/releases/download/(?:[\w.\-]*?[vV])?\$\{?([A-Z0-9_]+)\}?/([\w.\-]+)',
        flat,
    ):
        repo, var_name, filename = m.group(1), m.group(2), m.group(3)
        if var_name not in args:
            continue
        tool_name = re.split(r'[_\-]', filename)[0]
        if not tool_name or tool_name in seen:
            continue
        raw = args[var_name]
        pinned = _clean_debian_version(raw) or raw.lstrip("v")
        seen.add(tool_name)
        deps.append(Dep(name=tool_name, specified=raw, pinned=pinned,
                        source=r, registry_id=f"gh:{repo}"))

    # 2. APT packages with ARG-pinned versions — looked up via the APT Packages index.
    for m in re.finditer(r'([\w][\w.\-]+)=["\']?\$\{?([A-Z0-9_]+)\}?', flat):
        pkg, var_name = m.group(1), m.group(2)
        if var_name not in args or pkg in seen:
            continue
        raw = args[var_name]
        pinned = _clean_debian_version(raw)
        if not pinned:
            continue
        if not re.match(r'^[a-z][\w.\-]+$', pkg):
            continue
        seen.add(pkg)
        deps.append(Dep(name=pkg, specified=raw, pinned=pinned,
                        source=r, registry_id=f"apt:{pkg}"))

    # 3. pip pinned inline: python3 -m pip install ... "pip==x.y.z"
    for m in re.finditer(r'"pip==([\d][^"]+)"', flat):
        if "pip" not in seen:
            seen.add("pip")
            ver = m.group(1).strip()
            deps.append(Dep(name="pip", specified=f"=={ver}", pinned=ver,
                            source=r, registry_id="pypi:pip"))

    return deps

# ── Registry lookups ──────────────────────────────────────────────────────────

_fetch_errors: dict[str, str] = {}   # url → error description
_fetch_errors_lock = threading.Lock()


def _fetch_raw(url: str, timeout: int = 15) -> Optional[bytes]:
    import urllib.error
    last_err = ""
    for _ in range(2):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "dep-report/1.0 (OpenTRE)"})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except urllib.error.HTTPError as e:
            last_err = f"HTTP {e.code}"
            if e.code in (403, 404, 410):
                break  # no point retrying
        except Exception as e:
            last_err = type(e).__name__
    if last_err:
        hint = " (rate limited — set GITHUB_TOKEN or wait)" if "403" in last_err and "github" in url else ""
        msg = f"{last_err}{hint}: {url}"
        print(f"  warning: {msg}", file=sys.stderr)
        with _fetch_errors_lock:
            _fetch_errors[url] = last_err
    return None


def _fetch(url: str, timeout: int = 15) -> Optional[object]:
    raw = _fetch_raw(url, timeout)
    return json.loads(raw) if raw is not None else None


def _pypi_latest(name: str) -> str:
    data = _fetch(f"https://pypi.org/pypi/{name}/json")
    return (data or {}).get("info", {}).get("version", "")


def _npm_latest(name: str) -> str:
    data = _fetch(f"https://registry.npmjs.org/{name.replace('/', '%2F')}/latest")
    return (data or {}).get("version", "")


_MAVEN_PRERELEASE_RE = re.compile(r'(?i)(?:^|[-.])(alpha|beta|rc|cr|m\d+|preview|snapshot)(?:[-.]|\d*$)')


def _maven_latest(registry_id: str) -> str:
    """Look up the latest release from repo1's maven-metadata.xml (excludes pre-releases).

    Uses the static Maven Central file server rather than the search.maven.org
    solrsearch API, which is far more prone to rate-limiting/errors under
    concurrent lookups and whose "latestVersion" includes alpha/beta/rc builds.
    """
    _, group_id, artifact_id = registry_id.split(":", 2)
    group_path = group_id.replace(".", "/")
    url = f"https://repo1.maven.org/maven2/{group_path}/{artifact_id}/maven-metadata.xml"
    raw = _fetch_raw(url)
    if raw is None:
        return ""
    try:
        root = ET.fromstring(raw)
    except ET.ParseError:
        return ""
    versions = [v.text.strip() for v in root.findall(".//versioning/versions/version") if v.text and v.text.strip()]
    for v in reversed(versions):
        if not _MAVEN_PRERELEASE_RE.search(v):
            return v
    return versions[-1] if versions else ""


def _tf_provider_latest(source: str) -> str:
    parts = source.split("/")
    if len(parts) != 2:
        return ""
    data = _fetch(f"https://registry.terraform.io/v1/providers/{parts[0]}/{parts[1]}")
    return (data or {}).get("version", "")


def _tf_core_latest(registry_id: str) -> str:
    repo = "opentofu/opentofu" if registry_id == "__opentofu__" else "hashicorp/terraform"
    with _gh_semaphore:
        _gh_throttle()
        data = _fetch(f"https://api.github.com/repos/{repo}/releases/latest")
    return (data or {}).get("tag_name", "").lstrip("v")


def _gh_release_latest(repo: str) -> str:
    with _gh_semaphore:
        _gh_throttle()
        data = _fetch(f"https://api.github.com/repos/{repo}/releases/latest")
    tag = (data or {}).get("tag_name", "")
    m = re.search(r'(\d+\.\d+\.\d+)', tag)
    return m.group(1) if m else ""


# GitHub's abuse-detection limit rejects bursts of concurrent/rapid requests
# even well under the hourly quota, so serialize calls and space them out.
_gh_semaphore = threading.Semaphore(1)
_gh_throttle_lock = threading.Lock()
_gh_last_call = 0.0
_GH_MIN_INTERVAL = 1.0  # seconds between GitHub API calls


def _gh_throttle() -> None:
    global _gh_last_call
    with _gh_throttle_lock:
        wait = _gh_last_call + _GH_MIN_INTERVAL - time.monotonic()
        if wait > 0:
            time.sleep(wait)
        _gh_last_call = time.monotonic()


# Standard OS repo hosts whose Packages.gz files are large and contain no packages
# we track — skip them to avoid unnecessary multi-megabyte downloads.
_BASE_REPO_HOSTS = {
    "deb.debian.org", "security.debian.org",
    "archive.ubuntu.com", "security.ubuntu.com",
}


def _parse_apt_sources(
    sources_dir: Path = Path("/etc/apt/sources.list.d"),
) -> list[tuple[str, str, str]]:
    """Parse APT source files and return (base_url, suite, component) tuples.

    Handles both deb822 (.sources) and traditional one-line (.list) formats.
    Skips standard OS repos whose Packages.gz files are large and irrelevant.
    """
    import urllib.parse
    repos: list[tuple[str, str, str]] = []
    if not sources_dir.is_dir():
        return repos

    for path in sorted(sources_dir.iterdir()):
        try:
            text = path.read_text()
        except OSError:
            continue

        if path.suffix == ".sources":
            # deb822 format: stanzas separated by blank lines
            for stanza in re.split(r"\n\n+", text):
                fields: dict[str, str] = {}
                for line in stanza.splitlines():
                    if line.startswith("#") or ":" not in line or line.startswith(" "):
                        continue
                    key, _, val = line.partition(":")
                    fields[key.strip()] = val.strip()
                if "deb" not in fields.get("Types", "").split():
                    continue
                uri = fields.get("URIs", "").strip().rstrip("/")
                if not uri or urllib.parse.urlparse(uri).netloc in _BASE_REPO_HOSTS:
                    continue
                for suite in fields.get("Suites", "").split():
                    for component in fields.get("Components", "").split():
                        repos.append((uri, suite, component))

        elif path.suffix == ".list":
            # Traditional one-line format: deb [options] URI SUITE COMPONENT...
            for line in text.splitlines():
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                parts = re.sub(r"\[[^\]]*\]", "", line).split()
                if len(parts) < 4 or parts[0] != "deb":
                    continue
                uri, suite, components = parts[1].rstrip("/"), parts[2], parts[3:]
                if urllib.parse.urlparse(uri).netloc in _BASE_REPO_HOSTS:
                    continue
                for component in components:
                    repos.append((uri, suite, component))

    return repos


def _fetch_apt_index(
    repos: list[tuple[str, str, str]], arch: str = "amd64",
) -> dict[str, str]:
    """Download Packages.gz from each repo concurrently, return {pkg: latest_stable_version}."""
    def fetch_one(repo: tuple[str, str, str]) -> dict[str, list[str]]:
        base_url, suite, component = repo
        url = f"{base_url}/dists/{suite}/{component}/binary-{arch}/Packages.gz"
        req = urllib.request.Request(url, headers={"User-Agent": "dep-report/1.0 (OpenTRE)"})
        try:
            with urllib.request.urlopen(req, timeout=15) as r:
                raw = r.read()
        except Exception:
            return {}
        try:
            data = gzip.decompress(raw).decode()
        except Exception:
            try:
                data = raw.decode()
            except Exception:
                return {}
        pkgs: dict[str, list[str]] = {}
        name = ver = None
        for line in data.splitlines():
            if line.startswith("Package: "):
                name = line[9:]
            elif line.startswith("Version: "):
                ver = line[9:]
            elif not line.strip():
                if name and ver:
                    pkgs.setdefault(name, []).append(ver)
                name = ver = None
        return pkgs

    all_versions: dict[str, list[str]] = {}
    with ThreadPoolExecutor(max_workers=max(len(repos), 1)) as pool:
        for result in pool.map(fetch_one, repos):
            for pkg, versions in result.items():
                all_versions.setdefault(pkg, []).extend(versions)

    index: dict[str, str] = {}
    for pkg, versions in all_versions.items():
        best, best_sv = "", None
        for v in versions:
            if "~" in v.split("-")[0]:  # Debian pre-release (e.g. 1.6.0~alpha4)
                continue
            cleaned = _clean_debian_version(v)
            sv = _semver(cleaned)
            if sv and (best_sv is None or sv > best_sv):
                best, best_sv = cleaned, sv
        if best:
            index[pkg] = best
    return index


def _dockerfile_lookup_fn(apt_index: dict[str, str]):
    """Return a lookup function that uses the pre-built APT index for apt: packages."""
    def _lookup(registry_id: str) -> str:
        if registry_id.startswith("apt:"):
            return apt_index.get(registry_id[4:], "")
        if registry_id.startswith("gh:"):
            return _gh_release_latest(registry_id[3:])
        if registry_id.startswith("pypi:"):
            return _pypi_latest(registry_id[5:])
        return ""
    return _lookup


def _apply_results(deps: list[Dep], results: dict[str, str]) -> None:
    for d in deps:
        d.latest = results.get(d.registry_id, "")
        d.status = "no-pin" if not d.pinned else compare_versions(d.pinned, d.latest, d.precision)


def _enrich_deduped(deps: list[Dep], lookup_fn) -> None:
    """Enrich deps in place, making exactly one API call per unique registry_id."""
    unique = list({d.registry_id for d in deps if d.registry_id})
    if not unique:
        _apply_results(deps, {})
        return
    results: dict[str, str] = {}
    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        futures = {pool.submit(lookup_fn, rid): rid for rid in unique}
        for fut in as_completed(futures):
            results[futures[fut]] = fut.result() or ""
    _apply_results(deps, results)


def _enrich_terraform(deps: list[Dep]) -> None:
    unique = list({d.registry_id for d in deps if d.registry_id})
    if not unique:
        _apply_results(deps, {})
        return
    results: dict[str, str] = {}
    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        futures = {
            pool.submit(
                _tf_core_latest if rid in ("__terraform__", "__opentofu__") else _tf_provider_latest,
                rid,
            ): rid
            for rid in unique
        }
        for fut in as_completed(futures):
            results[futures[fut]] = fut.result() or ""
    _apply_results(deps, results)

# ── HTML rendering ────────────────────────────────────────────────────────────

_STATUS_META = {
    "up-to-date": ("#cce2d8", "#005a30", "Up to date"),
    "patch":       ("#d2e2f1", "#144e81", "Patch"),
    "minor":       ("#fce5bb", "#6a3d09", "Minor"),
    "major":       ("#f9d6d2", "#942514", "Major"),
    "no-pin":      ("#e4d5f1", "#4c2c92", "No pin"),
    "unknown":     ("#eaebec", "#383f43", "Unknown"),
}
_SORT_ORDER = {"major": 0, "minor": 1, "patch": 2, "no-pin": 3, "unknown": 4, "up-to-date": 5}


def _badge(status: str) -> str:
    bg, fg, label = _STATUS_META.get(status, _STATUS_META["unknown"])
    return (
        f'<span style="background:{bg};color:{fg};padding:3px 10px;'
        f'border-radius:3px;font-size:.8125rem;font-weight:600;white-space:nowrap">{label}</span>'
    )


def _flat(groups: Groups) -> list[Dep]:
    return [d for deps in groups.values() for d in deps]


def _status_counts(deps: list[Dep]) -> dict[str, int]:
    counts: dict[str, int] = {}
    for d in deps:
        counts[d.status] = counts.get(d.status, 0) + 1
    return counts


def _summary(deps: list[Dep]) -> str:
    counts = _status_counts(deps)
    parts = []
    for status in ("up-to-date", "patch", "minor", "major", "no-pin", "unknown"):
        n = counts.get(status, 0)
        if n:
            _, fg, label = _STATUS_META[status]
            parts.append(f'<span style="color:{fg};font-weight:700">{n}</span> {label}')
    return " &nbsp;·&nbsp; ".join(parts)


def _summary_swatches(deps: list[Dep]) -> str:
    counts = _status_counts(deps)
    parts = []
    for status in ("up-to-date", "patch", "minor", "major", "no-pin", "unknown"):
        n = counts.get(status, 0)
        if n:
            bg, _, label = _STATUS_META[status]
            parts.append(
                f'<span class="swatch-item">'
                f'<span class="swatch" style="background:{bg}"></span>'
                f'<strong>{n}</strong>&thinsp;{label}'
                f'</span>'
            )
    return "".join(parts)


def _table(deps: list[Dep]) -> str:
    rows = "".join(
        f"<tr>"
        f"<td><code>{d.name}</code></td>"
        f"<td><code>{d.specified}</code></td>"
        f"<td><code>{d.pinned or '—'}</code></td>"
        f"<td><code>{d.latest or '—'}</code></td>"
        f"<td>{_badge(d.status)}</td>"
        f"</tr>"
        for d in sorted(deps, key=lambda d: (_SORT_ORDER.get(d.status, 99), d.name.lower()))
    )
    return (
        "<table><thead><tr>"
        "<th>Package</th><th>Specified</th>"
        "<th>Pinned / installed</th><th>Latest</th><th>Status</th>"
        f"</tr></thead><tbody>{rows}</tbody></table>"
    )


def _groups_html(groups: Groups) -> str:
    html = ""
    for source, deps in sorted(groups.items()):
        body = _table(deps) if deps else '<p class="no-deps">No tracked dependencies</p>'
        html += (
            f'<div class="file-group">'
            f'<p class="file-heading"><code>{source}</code></p>'
            f'{body}'
            f'</div>'
        )
    return html


def _tab_id(title: str) -> str:
    return re.sub(r'\W+', '-', title.lower()).strip('-')


def _render(sections: Sections) -> str:
    all_deps = [d for grps in sections.values() for d in _flat(grps)]
    generated = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")

    active = [(t, g) for t, g in sections.items() if g]
    tab_buttons = ""
    tab_panels = ""
    for i, (title, groups) in enumerate(active):
        tid = _tab_id(title)
        cls = " active" if i == 0 else ""
        flat_deps = _flat(groups)
        tab_buttons += (
            f'<button class="tab-btn{cls}" onclick="showTab(\'{tid}\')" id="btn-{tid}">'
            f'{title}'
            f'<span class="tab-count">{len(flat_deps)}</span>'
            f'</button>'
        )
        unknown_deps = [d for d in flat_deps if d.status == "unknown"]
        warn_html = ""
        if unknown_deps:
            items = ", ".join(f"<code>{d.name}</code> ({d.registry_id})" for d in unknown_deps)
            warn_html = (
                f'<div class="fetch-warn">'
                f'<strong>Could not retrieve latest version for {len(unknown_deps)} package(s)</strong>'
                f'{items}. Check stderr output for details (likely a network error or GitHub rate limit).'
                f'</div>'
            )
        tab_panels += (
            f'<div class="tab-panel{cls}" id="panel-{tid}">'
            f'<div class="summary">{_summary_swatches(flat_deps)}</div>'
            f'{warn_html}'
            f'{_groups_html(groups)}'
            f'</div>'
        )

    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{REPORT_TITLE}</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
<style>
*,*::before,*::after{{box-sizing:border-box;margin:0;padding:0}}
body{{font-family:"Inter",system-ui,sans-serif;background:#f3f2f1;color:#0b0c0c;
     font-size:16px;line-height:1.5}}

html{{overflow-x:auto}}
.page{{max-width:1200px;min-width:min-content;margin:0 auto}}
.header-inner{{padding:2rem 2.5rem 0}}
.header-box{{background:#fff;border:1px solid #b1b4b6;border-top:6px solid #1d70b8;
             border-bottom:none;padding:1.25rem 1.75rem 1.25rem}}
.header-top{{display:flex;align-items:baseline;gap:1.5rem;margin-bottom:1rem}}
h1{{font-size:1.75rem;font-weight:700;color:#0b0c0c;letter-spacing:-.02em;line-height:1.2}}
.meta{{color:#505a5f;font-size:.9rem}}
.header-rule{{border:none;border-top:1px solid #b1b4b6;margin:0 0 .875rem}}
.header-counts{{display:flex;gap:1.25rem;flex-wrap:wrap;align-items:center;font-size:.9375rem}}
.swatch-item{{display:flex;align-items:center;gap:.4rem;color:#0b0c0c}}
.swatch{{display:inline-block;width:12px;height:12px;border-radius:2px;flex-shrink:0}}

.content{{padding:0 2.5rem;margin-bottom:2rem}}

.tabs{{background:#fff;border:1px solid #b1b4b6;border-top:none}}
.tab-bar{{display:flex;border-bottom:1px solid #b1b4b6;background:#fff;
          padding:.5rem .5rem 0;gap:.25rem;align-items:flex-end}}
.tab-btn{{flex:none;padding:.625rem 1.25rem;cursor:pointer;font-family:inherit;
          font-size:1rem;font-weight:500;color:#505a5f;background:#f3f2f1;
          border:1px solid #b1b4b6;border-bottom:none;border-radius:3px 3px 0 0;
          margin-bottom:-1px;transition:color .1s,background .1s;
          display:flex;align-items:center;gap:.5rem}}
.tab-btn:hover{{color:#0b0c0c;background:#eae9e8}}
.tab-btn.active{{color:#1d70b8;font-weight:600;background:#fff;
                 border-color:#b1b4b6;border-bottom-color:#fff}}
.tab-count{{background:#e2e0de;color:#505a5f;border-radius:3px;
            padding:1px 7px;font-size:.8125rem;font-weight:600}}
.tab-btn.active .tab-count{{background:#d2e2f1;color:#144e81}}

.tab-panel{{display:none;padding:2rem}}
.tab-panel.active{{display:block}}

.summary{{margin:0 0 2rem;font-size:.9375rem;color:#0b0c0c;
          display:flex;gap:1.25rem;flex-wrap:wrap;align-items:center}}

.fetch-warn{{background:#fef9ec;border:1px solid #f0c060;border-radius:3px;
             padding:.75rem 1rem;margin-bottom:2rem;font-size:.875rem;color:#5a4000}}
.fetch-warn strong{{display:block;margin-bottom:.25rem}}
.fetch-warn code{{background:#fdf0c0;color:#5a4000}}
.file-group{{margin-bottom:3rem}}
.no-deps{{font-size:.875rem;color:#505a5f;font-style:italic;margin:0}}
.file-group:last-child{{margin-bottom:0}}
.file-heading{{font-size:.8125rem;font-weight:700;color:#505a5f;margin:0 0 .875rem;
              text-transform:uppercase;letter-spacing:.08em;
              display:flex;align-items:center;gap:.625rem}}
.file-heading::before{{content:'';display:block;width:4px;height:1.1em;
                       background:#1d70b8;border-radius:1px;flex-shrink:0}}
.file-heading code{{background:none;padding:0;color:inherit;font-size:inherit;
                    font-weight:inherit;letter-spacing:inherit;text-transform:inherit}}

table{{width:100%;min-width:1050px;border-collapse:collapse;font-size:1rem;table-layout:fixed}}
th{{text-align:left;padding:.625rem 1rem;font-size:.8125rem;font-weight:700;
    color:#505a5f;text-transform:uppercase;letter-spacing:.06em;
    border-bottom:2px solid #0b0c0c}}
th:nth-child(1){{width:28%}}
th:nth-child(2){{width:22%}}
th:nth-child(3){{width:15%}}
th:nth-child(4){{width:15%}}
th:nth-child(5){{width:13%}}
td{{padding:.625rem 1rem;border-bottom:1px solid #b1b4b6;
    vertical-align:middle;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}}
tr:last-child td{{border-bottom:none}}
tr:hover td{{background:#f3f2f1}}
code{{font-family:"SFMono-Regular",Consolas,"Liberation Mono",monospace;
      font-size:.875em;background:#f3f2f1;color:#0b0c0c;padding:2px 6px;border-radius:2px}}
</style>
</head>
<body>
<div class="page">
  <div class="header-inner">
    <div class="header-box">
      <div class="header-top">
        <h1>{REPORT_TITLE}</h1>
        <span class="meta">Generated {generated}</span>
      </div>
      <hr class="header-rule">
      <div class="header-counts">{_summary_swatches(all_deps)}</div>
    </div>
  </div>
  <div class="content">
    <div class="tabs">
      <div class="tab-bar">{tab_buttons}</div>
      {tab_panels}
    </div>
  </div>
</div>
<script>
function showTab(id) {{
  document.querySelectorAll('.tab-btn').forEach(b => b.classList.remove('active'));
  document.querySelectorAll('.tab-panel').forEach(p => p.classList.remove('active'));
  document.getElementById('panel-' + id).classList.add('active');
  document.getElementById('btn-' + id).classList.add('active');
}}
</script>
</body>
</html>"""

# ── Main ──────────────────────────────────────────────────────────────────────

def main() -> None:
    global REPO_ROOT
    parser = argparse.ArgumentParser(
        description="Scan a repository for dependency versions and generate an HTML report."
    )
    parser.add_argument("repo_root", type=Path, help="Root directory of the repository to scan")
    parser.add_argument(
        "output", nargs="?", type=Path,
        help="Output HTML file (default: <repo_root>/dep_report.html)"
    )
    args = parser.parse_args()

    REPO_ROOT = args.repo_root.resolve()
    if not REPO_ROOT.is_dir():
        parser.error(f"repo_root is not a directory: {REPO_ROOT}")
    output = args.output or REPO_ROOT / "dep_report.html"

    print("Scanning repository...")

    # Python — one group per requirements*.txt file
    req_files = sorted(
        p for p in REPO_ROOT.rglob("requirements*.txt")
        if "node_modules" not in p.parts and ".git" not in p.parts
    )
    python_groups: Groups = {}
    for path in req_files:
        deps = parse_requirements(path)
        if deps:
            python_groups[_rel(path)] = deps
    python_deps = _flat(python_groups)
    print(f"  Python : {len(python_deps)} packages from {len(req_files)} files")

    # npm — one group per section (dependencies / devDependencies)
    pkg_json = REPO_ROOT / "ui" / "app" / "package.json"
    npm_groups: Groups = parse_package_json(pkg_json) if pkg_json.exists() else {}
    npm_deps = _flat(npm_groups)
    print(f"  npm    : {len(npm_deps)} packages")

    # Terraform — one group per providers*.tf file (base-template's is named
    # providers_base.tf so it isn't clobbered when COPY'd alongside a
    # template's own providers.tf during the Docker image build)
    tf_files = sorted(
        p for p in REPO_ROOT.rglob("providers*.tf")
        if "node_modules" not in p.parts and ".git" not in p.parts
    )
    tf_groups: Groups = {}
    for path in tf_files:
        deps = parse_providers_tf(path)
        if deps:
            tf_groups[_rel(path)] = deps
    tf_deps = _flat(tf_groups)
    print(f"  Terraform: {len(tf_deps)} entries from {len(tf_files)} files")

    # Java (Maven) — one group per pom.xml
    pom_files = sorted(
        p for p in REPO_ROOT.rglob("pom.xml")
        if "node_modules" not in p.parts and ".git" not in p.parts
    )
    maven_groups: Groups = {}
    for path in pom_files:
        deps = parse_pom_xml(path)
        if deps:
            maven_groups[_rel(path)] = deps
    maven_deps = _flat(maven_groups)
    print(f"  Maven  : {len(maven_deps)} dependencies from {len(pom_files)} files")

    # Dockerfiles — one group per Dockerfile
    df_files = sorted(
        p for p in REPO_ROOT.rglob("Dockerfile*")
        if "node_modules" not in p.parts and ".git" not in p.parts
    )
    docker_groups: Groups = {}
    for path in df_files:
        docker_groups[_rel(path)] = parse_dockerfile(path)
    docker_deps = _flat(docker_groups)
    print(f"  Dockerfiles: {len(docker_deps)} tools from {len(df_files)} files")

    # GitHub Actions — one group per workflow file
    workflow_dir = REPO_ROOT / ".github" / "workflows"
    gha_groups: Groups = parse_workflows(workflow_dir) if workflow_dir.is_dir() else {}
    gha_deps = _flat(gha_groups)
    print(f"  Actions: {len(gha_deps)} actions from {len(gha_groups)} workflows")

    print("\nFetching latest versions from registries (parallel)...")
    _enrich_deduped(python_deps, _pypi_latest)
    print("  PyPI done")
    _enrich_deduped(npm_deps, _npm_latest)
    print("  npm registry done")
    _enrich_terraform(tf_deps)
    print("  Terraform registry done")
    _enrich_deduped(maven_deps, _maven_latest)
    print("  Maven Central done")
    apt_repos = _parse_apt_sources()
    apt_index = _fetch_apt_index(apt_repos) if apt_repos else {}
    _enrich_deduped(docker_deps, _dockerfile_lookup_fn(apt_index))
    print("  APT + GitHub Releases done")
    _enrich_deduped(gha_deps, lambda rid: _gh_release_latest(rid[3:]) if rid.startswith("gh:") else "")
    print("  GitHub Actions done")

    sections: Sections = {
        "Python (pip)": python_groups,
        "npm / Node.js": npm_groups,
        "Terraform":     tf_groups,
        "Java (Maven)":  maven_groups,
        "Dockerfiles":   docker_groups,
        "GitHub Actions": gha_groups,
    }
    html = _render(sections)
    output.write_text(html, encoding="utf-8")
    print(f"\nReport written to: {output}")


if __name__ == "__main__":
    main()
