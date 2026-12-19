#!/usr/bin/env python3
"""Block public pushes containing likely credentials or personal data."""

from __future__ import annotations

import re
import subprocess
import sys

ZERO_SHA = re.compile(r"^0+$")
MAX_TEXT_BLOB_BYTES = 5 * 1024 * 1024

SENSITIVE_PATH = re.compile(
    r"(^|/)(?:\.env(?:\..*)?|auth\.json|credentials?\.json|secrets?\.json"
    r"|[^/]*\.(?:key|pem|p8|p12|mobileprovision|jks|keystore))$",
    re.IGNORECASE,
)

SENSITIVE_TEXT = (
    (
        "API token",
        re.compile(
            r"(?i)\b(?:sk-[A-Za-z0-9_-]{24,}|gh[pousr]_[A-Za-z0-9]{20,}"
            r"|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}"
            r"|AIza[0-9A-Za-z_-]{30,}|xox[baprs]-[A-Za-z0-9-]{10,})\b"
        ),
    ),
    ("Bearer token", re.compile(r"(?i)\bBearer\s+[A-Za-z0-9._~+/-]{20,}")),
    ("private key", re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----")),
    ("personal home path", re.compile(r"/Users/[A-Za-z0-9._-]+(?:/|$)")),
    (
        "email address",
        re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b"),
    ),
)


def git_output(*args: str) -> bytes:
    return subprocess.run(
        ["git", *args],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    ).stdout


def is_commit(revision: str) -> bool:
    return (
        subprocess.run(
            ["git", "cat-file", "-e", f"{revision}^{{commit}}"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        ).returncode
        == 0
    )


def tracking_base(remote: str, remote_ref: str) -> str | None:
    if remote_ref.startswith("refs/heads/"):
        branch = remote_ref.removeprefix("refs/heads/")
        candidate = f"refs/remotes/{remote}/{branch}"
        if is_commit(candidate):
            return candidate

    default_ref = f"refs/remotes/{remote}/HEAD"
    result = subprocess.run(
        ["git", "symbolic-ref", "--quiet", "--short", default_ref],
        check=False,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    if result.returncode == 0 and result.stdout.strip():
        candidate = f"refs/remotes/{result.stdout.strip()}"
        if is_commit(candidate):
            return candidate
    return None


def outgoing_commits(
    local_sha: str, remote_sha: str, remote: str, remote_ref: str
) -> list[str]:
    if ZERO_SHA.fullmatch(local_sha):
        return []

    if not ZERO_SHA.fullmatch(remote_sha) and is_commit(remote_sha):
        base = remote_sha
    else:
        base = tracking_base(remote, remote_ref)

    if not ZERO_SHA.fullmatch(remote_sha) and base is None:
        raise RuntimeError(
            "cannot identify the remote base commit safely; fetch the remote and retry"
        )

    args = ["rev-list", local_sha]
    if base is not None:
        args.append(f"^{base}")
    output = git_output(*args).decode("ascii").splitlines()
    return output


def scan_commit(commit: str, blob_cache: dict[str, str | None]) -> list[str]:
    issues: list[str] = []
    tree = git_output("ls-tree", "-r", "-z", commit)

    for entry in tree.split(b"\0"):
        if not entry:
            continue
        metadata, raw_path = entry.split(b"\t", 1)
        _mode, kind, object_id = metadata.split()
        if kind != b"blob":
            continue

        path = raw_path.decode("utf-8", errors="replace")
        if SENSITIVE_PATH.search(path):
            issues.append(f"{commit[:12]}:{path}: sensitive filename")
            continue

        oid = object_id.decode("ascii")
        if oid not in blob_cache:
            content = git_output("cat-file", "blob", oid)
            if len(content) > MAX_TEXT_BLOB_BYTES:
                blob_cache[oid] = None
            else:
                try:
                    blob_cache[oid] = content.decode("utf-8")
                except UnicodeDecodeError:
                    blob_cache[oid] = None

        text = blob_cache[oid]
        if text is None:
            issues.append(
                f"{commit[:12]}:{path}: non-text or oversized file requires manual review"
            )
            continue

        for label, pattern in SENSITIVE_TEXT:
            if pattern.search(text):
                issues.append(f"{commit[:12]}:{path}: possible {label}")

    return issues


def main() -> int:
    remote = sys.argv[1] if len(sys.argv) > 1 else "origin"
    updates = []
    for raw_line in sys.stdin.buffer.read().splitlines():
        fields = raw_line.decode("utf-8", errors="replace").split()
        if len(fields) != 4:
            print("Blocked push: could not parse Git pre-push update.", file=sys.stderr)
            return 1
        _local_ref, local_sha, remote_ref, remote_sha = fields
        updates.append((local_sha, remote_sha, remote, remote_ref))

    if not updates:
        return 0

    try:
        commits = sorted(
            {
                commit
                for local_sha, remote_sha, remote_name, remote_ref in updates
                for commit in outgoing_commits(
                    local_sha, remote_sha, remote_name, remote_ref
                )
            }
        )
        blob_cache: dict[str, str | None] = {}
        issues = [
            issue
            for commit in commits
            for issue in scan_commit(commit, blob_cache)
        ]
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(f"Blocked push: public-content check could not complete ({error}).", file=sys.stderr)
        return 1

    if issues:
        print("Blocked public push; review these files before retrying:", file=sys.stderr)
        for issue in issues:
            print(f"  {issue}", file=sys.stderr)
        return 1

    print(f"Public-content check passed for {len(commits)} outgoing commit(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
