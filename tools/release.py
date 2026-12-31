"""Build from a clean Git commit and verify the archives before promotion."""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import struct
import tempfile
import urllib.request
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
COMMON = {
    "README.md", "README.zh-CN.md", "THIRD_PARTY.md", "LICENSE", "VERSION", "thankyou!.jpg",
    "docs/brand/npc-insults-to-compliments.svg", "docs/images/no-more-insults.png",
    "docs/brand/install.svg", "docs/brand/install-zh.svg", "docs/brand/controls.svg", "docs/brand/controls-zh.svg",
    "setup/launcher.py", "setup/easy.py",
    "installer/Install.ps1", "installer/Session.ps1", "installer/Console.ps1",
}
SOURCE = COMMON | {
    ".github/ISSUE_TEMPLATE/bug.yml", "CHANGELOG.md", "Coverage.tsv", "docs/INSTALL.txt",
    "installer/Install.bat", "installer/Uninstall.bat",
    ".gitattributes", ".gitignore", ".github/workflows/checks.yml",
    "Release.ps1", "Setup.ps1", "build.ps1", "requirements.txt",
    "data/Contexts.tsv", "data/Targets.tsv", "data/Picks.tsv", "docs/Development.md",
    "src/NPCInsultsToCompliments.cpp", "src/Deactivate.cpp", "src/Runtime.h", "src/SpeechSelector.h",
    "src/Catalog.inc", "installer/previous.sha256",
    "tests/test_source.py", "tests/test.cpp", "tests/installer.ps1",
    "tools/Zig.ps1", "tools/catalog.py", "tools/release.py",
    "vendor/vise/LICENSE", "vendor/vise/vise.h",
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


def snapshot(draft):
    if Path(git("rev-parse", "--show-toplevel").decode().strip()).resolve() != ROOT:
        raise ValueError("Run Release.ps1 in a Git checkout of NPC Insults to Compliments.")
    if draft:
        commit = "local working tree (draft)"
        paths = git("ls-files", "-co", "--exclude-standard", "-z").decode().split("\0")
        files = {}
        for name in paths:
            path = ROOT / name
            if not name or not path.is_file():
                continue
            if path.resolve() != path:
                raise ValueError(f"Refusing linked file: {name}")
            data = path.read_bytes()
            files[name] = data if name.startswith("vendor/") or name.endswith((".png", ".jpg")) else data.replace(b"\r\n", b"\n")
    else:
        if git("status", "--porcelain", "--untracked-files=normal"):
            raise ValueError("Use -Draft for a working tree or commit the intended files first.")
        commit = git("rev-parse", "HEAD").decode().strip()
        with ZipFile(io.BytesIO(git("archive", "--format=zip", commit))) as z:
            files = {name: z.read(name) for name in z.namelist() if not name.endswith("/")}
    includes = {n for n in files if re.fullmatch(r"docs/releases/v\d+\.\d+\.\d+(?:-[a-z0-9.-]+)?\.md", n)}
    diff = files.keys() ^ (SOURCE | includes)
    if diff:
        raise ValueError(f"Review the source allowlist: {sorted(diff)}")
    shared = ROOT.parent / "installer/launcher.py"
    if shared.is_file() and shared.read_bytes().splitlines() != files["setup/launcher.py"].splitlines():
        raise ValueError("Shared launcher changed. Run python installer/sync.py in gta6mod before packaging.")
    version = files["VERSION"].decode().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+(?:-[a-z0-9.-]+)?", version):
        raise ValueError("Invalid VERSION")
    if os.getenv("GITHUB_REF_TYPE") == "tag" and os.getenv("GITHUB_REF_NAME") != "v" + version:
        raise ValueError("Git tag and VERSION differ")
    notes = f"docs/releases/v{version}.md"
    if notes not in files or not files[notes].startswith(f"# NPC Insults to Compliments v{version}\n".encode()):
        raise ValueError(f"Add release notes for {version}")
    expected = f"NPC-Insults-to-Compliments-{version}-Windows-x64.zip"
    if f"/releases/download/v{version}/{expected}".encode() not in files[notes]:
        raise ValueError("Fix player download link in the release notes")
    for name in ("README.md", "README.zh-CN.md", "docs/INSTALL.txt"):
        page = files[name].decode()
        for button in ("Install.bat", "Uninstall.bat"):
            if button not in page:
                raise ValueError(f"Missing {button} in {name}")
        if name.startswith("README"):
            if "/releases/latest" not in page:
                raise ValueError(f"Missing latest download in {name}")
            for link in re.findall(r'(?:href|src)="([^"]+)"', page):
                if link.startswith("#"):
                    if f'name="{link[1:]}"' not in page:
                        raise ValueError(f"Unknown section {link}")
                elif link not in COMMON:
                    raise ValueError(f"Missing player asset {link}")
    for launcher in ("installer/Install.bat", "installer/Uninstall.bat"):
        files[launcher] = files[launcher].replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
    print(f"Building NPC Insults to Compliments {version} from {commit}", flush=True)
    return files, version, notes


def verify_module(data, version, state):
    pe = struct.unpack_from("<I", data, 60)[0]
    if (data[:2] != b"MZ" or data[pe:pe+6] != b"PE\0\0\x64\x86"
            or not struct.unpack_from("<H",data,pe+22)[0] & 0x2000
            or b"vise_plugin_init" not in data
            or f"NPC Insults to Compliments {version} {state}".encode() not in data):
        raise ValueError(f"Wrong {state} module for {version}")


def embedded_python():
    name = "python-3.12.10-embed-amd64.zip"
    cached = ROOT / "build" / "deps" / name
    if cached.is_file():
        data = cached.read_bytes()
    else:
        with urllib.request.urlopen("https://www.python.org/ftp/python/3.12.10/" + name, timeout=90) as response:
            data = response.read()
    if digest(data) != "4acbed6dd1c744b0376e3b1cf57ce906f9dc9e95e68824584c8099a63025a3c3":
        raise ValueError("Unexpected embedded Python archive")
    with ZipFile(io.BytesIO(data)) as z:
        return {"setup/python/" + filename: z.read(filename) for filename in z.namelist()}


def build(zig, draft=False):
    files, version, notes = snapshot(draft)
    base = f"NPC-Insults-to-Compliments-{version}"
    releases = ROOT / "dist" / ("drafts" if draft else "releases")
    releases.mkdir(parents=True, exist_ok=True)
    dest = releases / ("v" + version)
    with tempfile.TemporaryDirectory(dir=releases, prefix="verify ") as stage:
        temp = Path(stage)
        out = temp / "artifacts"
        out.mkdir()
        src = out / f"{base}-source.zip"
        player = out / f"{base}-Windows-x64.zip"
        archive(src, base + "-source", files)
        if draft:
            dest = releases / ("v" + version + "-" + digest(src.read_bytes())[:10])
        with ZipFile(src) as z:
            z.extractall(temp)
        work = temp / (base + "-source")
        subprocess.run([sys.executable, "-B", "-X", "utf8", "-m", "unittest", "discover", "-s", "tests", "-v"],
                       cwd=work, check=True)
        subprocess.run(["pwsh", "-NoProfile", "-File", "Setup.ps1", "-BuildOnly", "-Zig", zig],
                       cwd=work, check=True)
        binary = (work / "build/NPCInsultsToCompliments.asi").read_bytes()
        deactivate = (work / "build/Deactivate.asi").read_bytes()
        verify_module(binary, version, "ready")
        verify_module(deactivate, version, "stopped")
        previous = files["installer/previous.sha256"].decode("ascii").splitlines()
        if len(set(previous)) != len(previous) or any(not re.fullmatch(r"[a-f0-9]{64}", h) for h in previous):
            raise ValueError("Invalid prior plugin hashes")
        payload = {name: files[name] for name in COMMON}
        payload["INSTALL.txt"] = files["docs/INSTALL.txt"]
        for button in ("Install.bat", "Uninstall.bat"):
            payload[button] = files["installer/" + button]
        payload["plugins/NPCInsultsToCompliments.asi"] = binary
        payload["installer/Deactivate.asi"] = deactivate
        payload["installer/payload.json"] = (json.dumps({
            "version": version, "plugin": digest(binary), "deactivate": digest(deactivate), "previous": previous,
        }, indent=2) + "\n").encode()
        # Bind the accepted upgrade hashes to this build, including the helper and plugin.
        key = "installer/Install.ps1"
        payload[key] = payload[key].replace(b"@MANIFEST_SHA256@", digest(payload["installer/payload.json"]).encode())
        payload.update(embedded_python())
        archive(player, base, payload)
        with ZipFile(player) as z:
            z.extractall(temp)
        package = temp / base
        subprocess.run([work / "build/test.exe", package / "plugins/NPCInsultsToCompliments.asi",
                        package / "installer/Deactivate.asi"], check=True)
        windows_ps = Path(os.environ["SystemRoot"]) / "System32/WindowsPowerShell/v1.0"
        args = []
        # A local build can exercise the genuine prior Tequila binary without redistributing it.
        old = ROOT / "dist/releases/v0.2.6/NPC-Insults-to-Compliments-0.2.6-Windows-x64.zip"
        if old.is_file():
            with ZipFile(old) as z:
                prior = z.read("NPC-Insults-to-Compliments-0.2.6/plugins/NPCInsultsToCompliments.asi")
            if digest(prior) not in previous:
                raise ValueError("Unexpected prior build")
            (temp / "previous.asi").write_bytes(prior)
            args = ["-Previous", temp / "previous.asi"]
        subprocess.run([windows_ps / "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
                        work / "tests/installer.ps1", "-Package", package, "-Sandbox", temp, *args],
                       env=dict(os.environ, PSModulePath=str(windows_ps / "Modules")), check=True)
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
    parser.add_argument("--draft", action="store_true")
    build(**vars(parser.parse_args()))
