#!/usr/bin/env python3
"""Copy every non-system dylib the app links against into Contents/Frameworks
and rewrite load commands so the app runs on Macs without Homebrew."""
import glob
import os
import shutil
import subprocess
import sys

app = sys.argv[1]
exe = os.path.join(app, "Contents", "MacOS", "AuroraPlay")
fw = os.path.join(app, "Contents", "Frameworks")
os.makedirs(fw, exist_ok=True)

prefix = subprocess.run(["brew", "--prefix"], capture_output=True, text=True).stdout.strip() or "/opt/homebrew"
SEARCH = [os.path.join(prefix, "lib")] + sorted(glob.glob(os.path.join(prefix, "opt", "*", "lib")))
SYSTEM = ("/usr/lib/", "/System/")


def run(*args):
    subprocess.run(args, check=True, capture_output=True)


def otool(flag, path):
    return subprocess.run(["otool", flag, path], check=True, capture_output=True, text=True).stdout.splitlines()


def install_id(path):
    lines = otool("-D", path)
    return lines[1].strip() if len(lines) > 1 else None


def deps(path):
    own = install_id(path)
    out = []
    for line in otool("-L", path)[1:]:
        dep = line.strip().split(" (")[0]
        if dep and dep != own:
            out.append(dep)
    return out


def rpaths(path):
    lines = otool("-l", path)
    res = []
    for i, line in enumerate(lines):
        if line.strip() == "cmd LC_RPATH":
            res.append(lines[i + 2].strip().split(" ")[1])
    return res


def resolve(dep, owner_orig):
    owner_dir = os.path.dirname(owner_orig)
    if dep.startswith("@loader_path/") or dep.startswith("@executable_path/"):
        cand = os.path.normpath(os.path.join(owner_dir, dep.split("/", 1)[1]))
        return cand if os.path.exists(cand) else None
    if dep.startswith("@rpath/"):
        name = dep[len("@rpath/"):]
        roots = [r.replace("@loader_path", owner_dir).replace("@executable_path", owner_dir) for r in rpaths(owner_orig)]
        for root in roots + SEARCH:
            cand = os.path.normpath(os.path.join(root, name))
            if os.path.exists(cand):
                return cand
        return None
    return dep if os.path.exists(dep) else None


copied = {}
queue = [(exe, exe)]
missing = []
while queue:
    target, orig = queue.pop()
    for dep in deps(target):
        if dep.startswith(SYSTEM):
            continue
        src = resolve(dep, orig)
        if not src:
            missing.append((dep, orig))
            continue
        name = os.path.basename(dep)
        dest = os.path.join(fw, name)
        if name not in copied:
            real = os.path.realpath(src)
            shutil.copy2(real, dest)
            os.chmod(dest, 0o755)
            run("install_name_tool", "-id", "@rpath/" + name, dest)
            for r in rpaths(dest):
                run("install_name_tool", "-delete_rpath", r, dest)
            run("install_name_tool", "-add_rpath", "@loader_path", dest)
            copied[name] = real
            queue.append((dest, real))
        run("install_name_tool", "-change", dep, "@rpath/" + name, target)

for r in rpaths(exe):
    if not r.startswith("@"):
        run("install_name_tool", "-delete_rpath", r, exe)
if "@executable_path/../Frameworks" not in rpaths(exe):
    run("install_name_tool", "-add_rpath", "@executable_path/../Frameworks", exe)

print(f"Bundled {len(copied)} libraries into {fw}")
if missing:
    for dep, owner in missing:
        print(f"ERROR: could not resolve {dep} (needed by {owner})", file=sys.stderr)
    sys.exit(1)

# Make sure nothing still points at Homebrew.
bad = []
for f in [exe] + glob.glob(os.path.join(fw, "*.dylib")):
    for dep in deps(f):
        if dep.startswith(prefix) or dep.startswith("/usr/local/"):
            bad.append((f, dep))
if bad:
    for f, dep in bad:
        print(f"ERROR: {f} still links {dep}", file=sys.stderr)
    sys.exit(1)
