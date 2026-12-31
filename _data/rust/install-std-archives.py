import json
from pathlib import Path
import shutil
import sys

stage, sysroot = map(Path, sys.argv[1:3])
triple, fixture = sys.argv[3:]
target = stage / "build-std" / triple
libdir = sysroot / "lib" / "rustlib" / target.name / "lib"
archives = {}
with (stage / "artifacts.jsonl").open() as events:
    for line in events:
        event = json.loads(line)
        if event["reason"] != "compiler-artifact" or event["target"]["name"] == fixture:
            continue
        for filename in event["filenames"]:
            path = Path(filename)
            if path.suffix == ".rlib" and path.is_relative_to(target):
                archives[event["target"]["name"]] = path

required = {"core", "alloc", "compiler_builtins", "panic_abort", "std"}
if missing := required - archives.keys():
    sys.exit(f"Cargo omitted standard library archives: {', '.join(sorted(missing))}")

manifest = libdir / f".{triple.rsplit('-', 1)[-1]}-std-archives"
previous = set(manifest.read_text().splitlines()) if manifest.exists() else set()
installed = {path.name for path in archives.values()}
libdir.mkdir(parents=True, exist_ok=True)
for path in archives.values():
    temp = stage / path.name
    shutil.copyfile(path, temp)
    temp.replace(libdir / path.name)
for name in previous - installed:
    if name == Path(name).name and name.startswith("lib") and name.endswith(".rlib"):
        (libdir / name).unlink(missing_ok=True)
temp = stage / manifest.name
temp.write_text("\n".join(sorted(installed)) + "\n")
temp.replace(manifest)
