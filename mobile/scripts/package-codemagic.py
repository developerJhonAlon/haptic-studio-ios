"""Create a source-only ZIP for GitHub. Does not upload or run a cloud build."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

root = Path(__file__).resolve().parents[2]
mobile = root / "mobile"
files = [root / name for name in (
    "codemagic.yaml", ".gitignore", ".gitattributes", "SUBIR-A-CODEMAGIC.md"
)]
files += [mobile / name for name in (
    "package.json", "app.json", "index.js", "App.js", "eas.json",
    ".gitignore", ".easignore", "README.md"
)]
lock = mobile / "package-lock.json"
if lock.is_file():
    files.append(lock)
for folder in ("src", "tests", "scripts", "modules"):
    files += [p for p in (mobile / folder).rglob("*") if p.is_file()
              and not any(part in ("node_modules", "__pycache__", ".git", "build")
                          for part in p.relative_to(mobile).parts)]

allowed = {".json", ".js", ".mjs", ".swift", ".podspec", ".md", ".sh", ".py", ".yaml"}
special = {".gitignore", ".gitattributes", ".easignore"}
for p in files:
    if not p.is_file():
        raise RuntimeError(f"Missing source: {p.relative_to(root)}")
    if p.suffix not in allowed and p.name not in special:
        raise RuntimeError(f"Not a source file: {p.relative_to(root)}")
    if p.name == "credentials.json" or p.name.startswith(".env"):
        raise RuntimeError("Credentials do not belong in the source ZIP")

archive = root / "HapticStudio-Codemagic.zip"
with ZipFile(archive, "w", compression=ZIP_DEFLATED) as z:
    for p in sorted(set(files)):
        z.write(p, p.relative_to(root).as_posix())
with ZipFile(archive) as z:
    assert z.testzip() is None
    assert "codemagic.yaml" in z.namelist()
    assert "mobile/modules/haptic-movie/ios/HapticMovieModule.swift" in z.namelist()
    assert "mobile/scripts/build-unsigned-ios.sh" in z.namelist()
    assert not any(n.endswith((".mp4", ".mov", ".haptic.json", ".p12", ".mobileprovision")) for n in z.namelist())
    print(f"ZIP verificado: {len(z.namelist())} archivos de codigo y documentacion.")
print(f"{archive.name}: {archive.stat().st_size:,} bytes")
