#!/usr/bin/env python3
"""
merge_tracker.py

Tracks upstream commits you're evaluating for merge into your fork, in a
plain CSV, with three subcommands:

  update      Pull new commits from upstream git log and append them
              (dedup'd by hash -- never touches existing rows)
  set-status  Update one commit's status/comment, auto-stamping status_date
  render      Render the CSV to Markdown (with Hugo frontmatter) or HTML

CSV columns, grouped by prefix:
  commit_date, commit_hash, commit_title   -- from git, never edited by hand
  status, status_date, status_comment      -- yours, edited via set-status

  - status        = blank (default, shown as "waiting-triage"), merged, or
                     rejected (deliberately not merging)

  - commit_date  = commit COMMITTER date -- the moment this commit landed on
                   the branch you're walking (e.g. when a PR was squash-
                   merged into main), NOT when the original work was
                   authored. For squash-merged feature branches, author date
                   can reflect whenever the branch work started, days/weeks
                   earlier, so committer date is what you want for "merged
                   into upstream main on this date."
  - status_date  = when YOU last changed status -- set via `set-status`,
                   not touched by `update`

Do not hand-edit status/status_date/status_comment -- use `set-status` so
status_date stays accurate.

Examples:
    # first run -- clones the upstream repo into /tmp automatically,
    # then populates from scratch
    python3 merge_tracker.py update --csv merge_tracker.csv --since "1 month ago"

    # later runs -- fetches the existing /tmp clone, continues
    # automatically from the newest recorded commit
    python3 merge_tracker.py update --csv merge_tracker.csv

    # mark a commit's status (hash can be a prefix)
    python3 merge_tracker.py set-status --csv merge_tracker.csv --hash abc1234 \\
        --status merged --comment "clean cherry-pick"

    # render for the docs site
    python3 merge_tracker.py render --csv merge_tracker.csv --format md \\
        --out content/docs/merge-tracker.md
"""

import argparse
import csv
import html
import os
import subprocess
import sys
from datetime import date, datetime, timezone

UPSTREAM_URL = "https://github.com/microsoft/AzureTRE"
CLONE_PATH = "/tmp/azuretre-upstream.git"

HEADERS = ["commit_date", "commit_hash", "commit_title", "status", "status_date", "status_comment"]
SEP = "\x1f"  # unit separator -- won't collide with commit message text

STATUS_COLORS = {
    "merged": "#1a7f37",
    "partially-merged": "#9a6700",
    "rejected": "#b01b1b",
    "": "#505a5f",  # blank -- not yet triaged
}

HTML_TEMPLATE = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Open TRE merge tracker</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
<style>
*,*::before,*::after{{box-sizing:border-box;margin:0;padding:0}}
body{{font-family:"Inter",system-ui,sans-serif;background:#f3f2f1;color:#0b0c0c;
     font-size:16px;line-height:1.5}}

html{{overflow-x:auto}}
.header{{background:#f3f2f1;padding:2rem 0 0}}
.header-inner,.content{{max-width:1800px;min-width:calc(900px + 9rem + 2px);margin:0 auto;padding:0 2.5rem}}
.content{{margin-bottom:2rem}}
.header-box{{background:#fff;border:1px solid #b1b4b6;border-top:6px solid #1d70b8;
             border-bottom:none;padding:1.25rem 1.75rem 0}}
.header-top{{display:flex;align-items:baseline;gap:1.5rem;margin-bottom:.5rem}}
h1{{font-size:1.75rem;font-weight:700;color:#0b0c0c;letter-spacing:-.02em;line-height:1.2}}
.generated{{color:#505a5f;font-size:.9rem}}
.meta{{color:#505a5f;font-size:.9rem;margin-bottom:1.25rem}}
.header-rule{{border:none;border-top:1px solid #b1b4b6;margin:0}}

.panel{{background:#fff;border:1px solid #b1b4b6;border-top:none;padding:1.0rem 2rem}}

table{{border-collapse:collapse;width:100%;min-width:900px;font-size:.8125rem}}
th{{text-align:left;padding:.625rem 1rem;font-size:.8125rem;font-weight:700;
    color:#505a5f;text-transform:uppercase;letter-spacing:.06em;
    border-bottom:2px solid #0b0c0c}}
td{{padding:.625rem 1rem;border-bottom:1px solid #b1b4b6;vertical-align:top}}
tr:last-child td{{border-bottom:none}}
tr.pending td{{background:#f3f2f1}}
tr:hover td{{background:#e8e7e5}}
code{{font-family:"SFMono-Regular",Consolas,"Liberation Mono",monospace;
      font-size:.875em;background:#f3f2f1;color:#0b0c0c;padding:2px 6px;border-radius:2px}}
.status{{font-weight:600}}
.inception{{text-align:center;font-style:italic;color:#505a5f}}
</style>
</head>
<body>
<div class="header">
  <div class="header-inner">
    <div class="header-box">
      <div class="header-top">
        <h1>Open TRE merge tracker</h1>
        <span class="generated">Generated {generated}</span>
      </div>
      <p class="meta">{count} commits tracked from upstream repo <a href="{commit_url_base}">{commit_url_base}</a></p>
      <hr class="header-rule">
    </div>
  </div>
</div>
<div class="content">
  <div class="panel">
    <table>
    <thead>
    <tr><th>Upstream commit date</th><th>Commit hash</th><th>Commit title</th><th>Merge status</th><th>Status date</th><th>Comment</th></tr>
    </thead>
    <tbody>
    {rows}
    </tbody>
    </table>
  </div>
</div>
</body>
</html>
"""

FRONTMATTER = """---
title: "Open TRE upstream merge tracker"
date: {date}
draft: false
---

"""


# ---------- update ----------

def ensure_repo(repo_path, url, no_fetch):
    """Clone the bare repo if it doesn't exist yet; otherwise fetch it,
    unless --no-fetch was passed."""
    if not os.path.isdir(repo_path):
        print(f"No local clone at {repo_path} -- cloning {url} ...")
        result = subprocess.run(["git", "clone", "--mirror", url, repo_path], capture_output=True, text=True)
        if result.returncode != 0:
            sys.exit(f"git clone failed: {result.stderr}")
        print("Clone complete.")
    elif not no_fetch:
        print(f"Fetching latest into {repo_path} ...")
        result = subprocess.run(
            ["git", "-C", repo_path, "fetch", "--all", "--prune"], capture_output=True, text=True
        )
        if result.returncode != 0:
            sys.exit(f"git fetch failed: {result.stderr}")
        print("Fetch complete.")


def get_git_log(repo, branch, since):
    # %cd = committer date, i.e. when this commit landed on `branch`.
    # git log's --since/--until filter on committer date by default too,
    # so this stays consistent with what we display.
    fmt = f"%cd{SEP}%h{SEP}%s"
    cmd = ["git", "-C", repo, "log", branch, "--date=format:%Y-%m-%d %H:%M", f"--pretty=format:{fmt}"]
    if since:
        cmd.insert(4, f"--since={since}")
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"git log failed: {result.stderr}")
    lines = [line for line in result.stdout.splitlines() if line.strip()]
    commits = []
    for line in lines:
        cdate, h, title = line.split(SEP, 2)
        commits.append((cdate, h, title))
    return commits  # newest first, matching git log order


def load_existing(csv_path):
    try:
        with open(csv_path, newline="", encoding="utf-8") as f:
            rows = list(csv.DictReader(f))
        return rows
    except FileNotFoundError:
        return []


def cmd_update(args):
    ensure_repo(args.repo, args.url, args.no_fetch)

    existing_rows = load_existing(args.csv)
    existing_hashes = {r["commit_hash"] for r in existing_rows}
    newest_date = max((r["commit_date"] for r in existing_rows), default=None)

    since = args.since
    if since is None:
        if newest_date:
            # CSV already has data -- continue from the last recorded commit
            since = newest_date
        else:
            # CSV is missing or empty -- no --since given, so default to a
            # sane starting window rather than pulling entire project history
            since = "1 month ago"
            print(f"No --since given and CSV has no data yet -- defaulting to since={since!r}")

    commits = get_git_log(args.repo, args.branch, since)

    new_rows = [
        {"commit_date": cdate, "commit_hash": h, "commit_title": title,
         "status": "", "status_date": "", "status_comment": ""}
        for cdate, h, title in commits if h not in existing_hashes
    ]

    # Re-sort the full set rather than trust append order: git log's traversal
    # isn't strictly monotonic by committer date across non-linear history, so
    # successive `update` runs can otherwise interleave out of order.
    all_rows = sorted(existing_rows + new_rows, key=lambda r: r["commit_date"])

    with open(args.csv, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=HEADERS)
        writer.writeheader()
        writer.writerows(all_rows)

    print(f"Added {len(new_rows)} new commit(s). Skipped {len(commits) - len(new_rows)} already recorded.")
    print(f"Saved to {args.csv}")


# ---------- set-status ----------

def cmd_set_status(args):
    with open(args.csv, newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))

    matches = [r for r in rows if r["commit_hash"].startswith(args.hash)]
    if not matches:
        raise SystemExit(f"No commit found matching hash prefix '{args.hash}'")
    if len(matches) > 1:
        raise SystemExit(f"Ambiguous hash prefix '{args.hash}' matches {len(matches)} commits -- use a longer prefix")

    row = matches[0]
    row["status"] = "" if args.status == "waiting-triage" else args.status
    row["status_date"] = date.today().isoformat()
    if args.comment is not None:
        row["status_comment"] = args.comment

    with open(args.csv, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=HEADERS)
        writer.writeheader()
        writer.writerows(rows)

    print(f"Updated {row['commit_hash']} ({row['commit_title']}) -> status={row['status'] or '(waiting-triage)'}, status_date={row['status_date']}")


# ---------- render ----------

def format_display_date(commit_date):
    dt = datetime.strptime(commit_date, "%Y-%m-%d %H:%M")
    return dt.strftime("%d %b %Y %H:%M")


def render_markdown(rows, frontmatter, commit_url_base):
    out = []
    if frontmatter:
        out.append(FRONTMATTER.format(date=date.today().isoformat()))
    out.append("| Upstream commit date | Commit hash | Commit title | Merge status | Status date | Comment |")
    out.append("|---|---|---|---|---|---|")
    for r in rows:
        title = r["commit_title"].replace("|", "\\|")
        comment = r["status_comment"].replace("|", "\\|")
        status = r["status"] or "waiting-triage"
        hash_link = f"[`{r['commit_hash']}`]({commit_url_base}/commit/{r['commit_hash']})"
        out.append(
            f"| {format_display_date(r['commit_date'])} | {hash_link} | {title} | {status} | {r['status_date']} | {comment} |"
        )
    out.append("")
    out.append("*(Open TRE project inception)*")
    return "\n".join(out) + "\n"


def render_html(rows, commit_url_base):
    body_rows = []
    for r in rows:
        color = STATUS_COLORS.get(r["status"].strip().lower(), "#1f2328")
        status = r["status"] or "waiting-triage"
        pending_cls = " class=\"pending\"" if not r["status"].strip() else ""
        commit_url = f"{commit_url_base}/commit/{r['commit_hash']}"
        body_rows.append(
            f"<tr{pending_cls}>"
            f"<td>{html.escape(format_display_date(r['commit_date']))}</td>"
            f"<td><a href=\"{html.escape(commit_url)}\"><code>{html.escape(r['commit_hash'])}</code></a></td>"
            f"<td>{html.escape(r['commit_title'])}</td>"
            f"<td class=\"status\" style=\"color:{color}\">{html.escape(status)}</td>"
            f"<td>{html.escape(r['status_date'])}</td>"
            f"<td>{html.escape(r['status_comment'])}</td>"
            "</tr>"
        )
    body_rows.append('<tr><td colspan="6" class="inception">(Open TRE inception)</td></tr>')
    return HTML_TEMPLATE.format(
        count=len(rows),
        commit_url_base=commit_url_base,
        generated=datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        rows="\n".join(body_rows),
    )


def cmd_render(args):
    with open(args.csv, newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))

    # newest first for docs readability
    rows = list(reversed(rows))

    commit_url_base = args.commit_url_base.rstrip("/")

    if args.format == "md":
        content = render_markdown(rows, frontmatter=not args.no_frontmatter, commit_url_base=commit_url_base)
    else:
        content = render_html(rows, commit_url_base=commit_url_base)

    with open(args.out, "w", encoding="utf-8") as f:
        f.write(content)

    print(f"Wrote {len(rows)} rows to {args.out}")


# ---------- CLI ----------

def main():
    ap = argparse.ArgumentParser(description="Track upstream commits for a fork's merge status.")
    sub = ap.add_subparsers(dest="command", required=True)

    p_update = sub.add_parser("update", help="Pull new commits from git log and append them")
    p_update.add_argument("--repo", default=CLONE_PATH, help=f"Path to local mirror clone (default: {CLONE_PATH})")
    p_update.add_argument("--url", default=UPSTREAM_URL, help=f"Upstream repo URL, used only if --repo doesn't exist yet (default: {UPSTREAM_URL})")
    p_update.add_argument("--branch", default="main")
    p_update.add_argument("--csv", default="merge_tracker.csv", help="Path to tracker CSV (default: merge_tracker.csv in cwd)")
    p_update.add_argument("--since", default=None, help="Defaults to the last recorded commit date, or '1 month ago' if the CSV has no data yet")
    p_update.add_argument("--no-fetch", action="store_true", help="Skip fetching latest upstream changes before reading log")
    p_update.set_defaults(func=cmd_update)

    p_status = sub.add_parser("set-status", help="Update one commit's status")
    p_status.add_argument("--csv", default="merge_tracker.csv", help="Path to tracker CSV (default: merge_tracker.csv in cwd)")
    p_status.add_argument("--hash", required=True, help="Full or prefix commit hash")
    p_status.add_argument("--status", required=True, choices=["merged", "rejected", "waiting-triage"], help="'waiting-triage' resets back to blank (not yet triaged)")
    p_status.add_argument("--comment", default=None, help="If omitted, existing comment is left as-is")
    p_status.set_defaults(func=cmd_set_status)

    p_render = sub.add_parser("render", help="Render the CSV to Markdown or HTML")
    p_render.add_argument("--csv", default="merge_tracker.csv", help="Path to tracker CSV (default: merge_tracker.csv in cwd)")
    p_render.add_argument("--format", choices=["md", "html"], required=True)
    p_render.add_argument("--out", required=True)
    p_render.add_argument("--no-frontmatter", action="store_true", help="Skip Hugo frontmatter (md only)")
    p_render.add_argument("--commit-url-base", default=UPSTREAM_URL, help=f"Repo URL used to build commit links, e.g. BASE/commit/HASH (default: {UPSTREAM_URL})")
    p_render.set_defaults(func=cmd_render)

    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
