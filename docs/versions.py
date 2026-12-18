"""Assemble a Pages site from the verified Bonito build and saved snapshots."""

import json
import re
import shutil
import sys
from pathlib import Path
from urllib.parse import quote


def release(name):
    match = re.fullmatch(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", name)
    return tuple(map(int, match.groups())) if match else None


def redirect(path, destination):
    # Keep old gallery URLs, including ?mesh=... and #section. A relative URL
    # also works under a GitHub project prefix or a local preview directory.
    path.parent.mkdir(parents=True, exist_ok=True)
    destination = quote(destination)
    path.write_text(
        '<!doctype html><meta charset="utf-8"><title>AMAPSim.jl</title>\n'
        f'<script>location.replace("{destination}" + location.search + location.hash)</script>\n'
        f'<meta http-equiv="refresh" content="0;url={destination}">\n'
        f'<a href="{destination}">Open the AMAPSim guide</a>\n',
        encoding="utf-8",
    )


def assemble(build, site, version):
    """Only site/dev and site/vX.Y.Z are stored. Regenerate all aliases on deploy."""
    if version != "dev" and not release(version):
        raise ValueError(f"Expected dev or a release tag, got {version!r}")
    for page in ("index.html", "gallery.html"):
        html = (build / page).read_text(encoding="utf-8")
        if 'class="VPVersion"' not in html or '../versions.js' not in html:
            raise ValueError(f"Missing Bonito version selector on {page}")

    snapshot = site / version
    if version == "dev" and snapshot.exists():
        if 'class="VPVersion"' not in (snapshot / "index.html").read_text(encoding="utf-8"):
            raise ValueError(f"Refusing to replace an unknown directory: {snapshot}")
        shutil.rmtree(snapshot)
    # Retrying a deployment must leave the original release intact.
    if not snapshot.exists():
        shutil.copytree(build, snapshot, ignore=shutil.ignore_patterns(".DS_Store"))

    releases = sorted(
        (p.name for p in site.iterdir() if p.is_dir() and release(p.name)),
        key=release, reverse=True,
    )
    versions = ["stable", *releases] if releases else []
    if (site / "dev" / "index.html").is_file():
        versions.append("dev")
    (site / "versions.js").write_text(
        f"var DOC_VERSIONS = {json.dumps(versions)};\n", encoding="utf-8"
    )

    # Root links follow stable after the first release. Keep newer pages
    # reachable from their original URLs even before their first release.
    default = releases[0] if releases else "dev"
    for name in dict.fromkeys(("dev", default)):
        for page in (site / name).rglob("*.html"):
            relative = page.relative_to(site / name)
            prefix = "../" * (len(relative.parts) - 1)
            redirect(site / relative, f"{prefix}{name}/{relative.as_posix()}")
            if releases and name == default:
                redirect(site / "stable" / relative, f"../{prefix}{name}/{relative.as_posix()}")


if __name__ == "__main__":
    build, site, version = sys.argv[1:]
    assemble(Path(build), Path(site), version)
