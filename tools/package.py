"""Builds dist/BankDistro-<version>.zip for a manual CurseForge upload,
plus dist/changelog-<version>.md (this version's notes, for the upload form).

The zip holds a single BankDistro/ folder (what goes into Interface/AddOns).
The version is read from BankDistro/BankDistro.toc and must be the newest
version in CHANGELOG.md.
usage: python tools/package.py
"""
import os, re, sys, zipfile

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
addon = os.path.join(root, "BankDistro")
toc = open(os.path.join(addon, "BankDistro.toc"), encoding="utf-8").read()

version = re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)
if "AUTHOR_NAME_HERE" in toc:
    sys.exit("Set ## Author in BankDistro/BankDistro.toc before packaging.")

if "@" in toc:
    sys.exit("The TOC still holds a packager token (@...@); set real values for a manual upload.")
if not re.search(r"^## Interface:\s*\d+", toc, re.M):
    sys.exit("## Interface is missing from the TOC.")

# this version's notes must be the first section of the changelog
log = open(os.path.join(root, "CHANGELOG.md"), encoding="utf-8").read()
sections = re.split(r"^## ", log, flags=re.M)[1:]
if not sections or sections[0].split()[0] != version:
    sys.exit("CHANGELOG.md must start with a '## %s' section." % version)
notes = "## " + sections[0].rstrip() + "\n"

# every file listed in the TOC must exist
for line in toc.splitlines():
    line = line.strip()
    if line and not line.startswith("#"):
        path = os.path.join(addon, line.replace("\\", os.sep))
        if not os.path.isfile(path):
            sys.exit("Missing file listed in the TOC: " + line)

os.makedirs(os.path.join(root, "dist"), exist_ok=True)
out = os.path.join(root, "dist", "BankDistro-%s.zip" % version)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for folder, _, files in os.walk(addon):
        for name in sorted(files):
            full = os.path.join(folder, name)
            rel = os.path.relpath(full, root).replace(os.sep, "/")
            z.write(full, rel)
print("wrote", out)
notes_out = os.path.join(root, "dist", "changelog-%s.md" % version)
with open(notes_out, "w", encoding="utf-8", newline="\n") as f:
    f.write(notes)
print("wrote", notes_out)
