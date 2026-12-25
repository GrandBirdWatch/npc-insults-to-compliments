"""Build from a clean Git commit and verify the archives before promotion."""
import argparse
import hashlib
import io
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
COMMON = {
    "README.md", "README.zh-CN.md", "THIRD_PARTY.md", "LICENSE", "VERSION",
    "installer/Install.ps1", "Coverage.tsv", "thankyou!.jpg",
}
SOURCE = COMMON | {
    ".gitattributes", ".gitignore", ".github/workflows/checks.yml",
    "Release.ps1", "Setup.ps1", "build.ps1", "requirements.txt",
    "data/Contexts.tsv", "data/Targets.tsv", "data/Picks.tsv", "docs/Development.md",
    "src/NPCInsultsToCompliments.cpp", "src/Runtime.h", "src/Catalog.inc",
    "tests/test_source.py", "tests/test.cpp", "tests/installer.ps1",
    "tools/Zig.ps1", "tools/catalog.py", "tools/release.py",
    "vendor/vise/LICENSE", "vendor/vise/vise.h", "installer/Install NPC Insults to Compliments.cmd",
}


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def archive(path, prefix, files):
    # Stable order, timestamp and file attributes, independent of checkout time.
    with ZipFile(path, "w") as z:
        for name, data in sorted(files.items()):
            info = ZipInfo(prefix + "/" + name)
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            z.writestr(info, data, compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(path) as z:
        if z.testzip() or len(z.namelist()) != len(files):
            raise ValueError(f"Bad ZIP: {path}")
        for name, data in files.items():
            if z.read(prefix + "/" + name) != data:
                raise ValueError(f"Bad entry: {name}")


def snapshot():
    if Path(git("rev-parse", "--show-toplevel").decode().strip()).resolve() != ROOT:
        raise ValueError("Run Release.ps1 in a Git checkout of NPC Insults to Compliments.")
    if git("status", "--porcelain", "--untracked-files=normal"):
        raise ValueError("Commit your intended files first. Check git status.")
    commit = git("rev-parse", "HEAD").decode().strip()
    with ZipFile(io.BytesIO(git("archive", "--format=zip", commit))) as z:
        files = {name: z.read(name) for name in z.namelist() if not name.endswith("/")}
    includes = {n for n in files if re.fullmatch(r"docs/releases/v\d+\.\d+\.\d+(?:-[a-z0-9.-]+)?\.md", n)}
    diff = files.keys() ^ (SOURCE | includes)
    if diff:
        raise ValueError(f"Review the source allowlist: {sorted(diff)}")
    version = files["VERSION"].decode().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+(?:-[a-z0-9.-]+)?", version):
        raise ValueError("Invalid VERSION")
    if os.getenv("GITHUB_REF_TYPE") == "tag" and os.getenv("GITHUB_REF_NAME") != "v" + version:
        raise ValueError("Git tag and VERSION differ")
    notes = f"docs/releases/v{version}.md"
    if notes not in files or not files[notes].startswith(f"# NPC Insults to Compliments v{version}\n".encode()):
        raise ValueError(f"Add release notes for {version}")
    for name in ["README.md", "README.zh-CN.md", notes]:
        if f"NPC-Insults-to-Compliments-{version}-Windows-x64.zip".encode() not in files[name]:
            raise ValueError(f"Update the download name in {name}")
    launcher = "installer/Install NPC Insults to Compliments.cmd"
    files[launcher] = files[launcher].replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
    print(f"Building NPC Insults to Compliments {version} from {commit}", flush=True)
    return files, version, notes


def build(zig):
    files, version, notes = snapshot()
    base = f"NPC-Insults-to-Compliments-{version}"
    releases = ROOT / "dist/releases"
    releases.mkdir(parents=True, exist_ok=True)
    dest = releases / ("v" + version)
    with tempfile.TemporaryDirectory(dir=releases, prefix="verify ") as stage:
        temp = Path(stage)
        out = temp / "artifacts"
        out.mkdir()
        src = out / f"{base}-source.zip"
        player = out / f"{base}-Windows-x64.zip"
        archive(src, base + "-source", files)
        with ZipFile(src) as z:
            z.extractall(temp)
        work = temp / (base + "-source")
        subprocess.run([sys.executable, "-B", "-X", "utf8", "-m", "unittest", "discover", "-s", "tests", "-v"],
                       cwd=work, check=True)
        subprocess.run(["pwsh", "-NoProfile", "-File", "Setup.ps1", "-BuildOnly", "-Zig", zig],
                       cwd=work, check=True)
        binary = (work / "build/NPCInsultsToCompliments.asi").read_bytes()
        payload = {name: files[name] for name in COMMON | {notes}}
        payload["Install NPC Insults to Compliments.cmd"] = files["installer/Install NPC Insults to Compliments.cmd"]
        payload["plugins/NPCInsultsToCompliments.asi"] = binary
        payload["plugins/NPCInsultsToCompliments.asi.sha256"] = (digest(binary) + "\n").encode()
        archive(player, base, payload)
        with ZipFile(player) as z:
            z.extractall(temp)
        package = temp / base
        subprocess.run([work / "build/test.exe", package / "plugins/NPCInsultsToCompliments.asi"], check=True)
        subprocess.run(["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
                        work / "tests/installer.ps1", "-Package", package, "-Sandbox", temp], check=True)
        (out / "Release-Notes.md").write_bytes(files[notes])
        sums = "".join(f"{digest(p.read_bytes())}  {p.name}\n" for p in (player, src))
        (out / "SHA256SUMS.txt").write_bytes(sums.encode())
        if dest.exists():
            if (set(p.name for p in dest.iterdir()) != set(p.name for p in out.iterdir()) or
                    any(p.read_bytes() != (dest / p.name).read_bytes() for p in out.iterdir())):
                raise FileExistsError(f"Different artifacts at {dest}. Keep them and bump VERSION or move them aside.")
            print("Verified identical release.")
        else:
            out.rename(dest)
    print(dest)
    print(sums)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--zig", required=True)
    build(parser.parse_args().zig)
