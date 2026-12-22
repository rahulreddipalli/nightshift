"""Package the exact client source and pinned upstream checkout for APK recipients.

Use BEFORE patching/building the upstream checkout. Git-tracked files only, including
recursive submodule files; no runner credentials, generated SDK binaries or .git.
"""
from __future__ import annotations

import argparse
import pathlib
import subprocess
import tarfile

CLIENT = pathlib.Path(__file__).resolve().parents[1]
ROOT = CLIENT.parent


def tracked_files(directory: pathlib.Path) -> list[str]:
    result = subprocess.check_output(
        ["git", "ls-files", "--recurse-submodules", "-z"], cwd=directory)
    return [entry.decode() for entry in result.split(b"\0") if entry]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artemis", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    artemis = args.artemis.resolve()
    with tarfile.open(args.output, "w:gz", dereference=False) as archive:
        for path in tracked_files(artemis):
            file = artemis / path
            if not file.is_file() and not file.is_symlink():
                raise ValueError(f"Missing upstream tracked file: {path}")
            archive.add(file, arcname=f"artemis/{path}", recursive=False)
        for path in tracked_files(ROOT):
            if path.startswith("client/") or path in ["README.md", ".github/workflows/check.yml"]:
                archive.add(ROOT / path, arcname=f"nightshift/{path}", recursive=False)
        lock = CLIENT / "pubspec.lock"
        if lock.exists() and "client/pubspec.lock" not in tracked_files(ROOT):
            archive.add(lock, arcname="nightshift/client/pubspec.lock", recursive=False)


if __name__ == "__main__":
    main()
