#!/usr/bin/env python3
"""Build a release ZIP from an explicit file allowlist; never zip the work tree."""
import hashlib
import json
import pathlib
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
DIST = ROOT / 'dist'


def main():
    DIST.mkdir(exist_ok=True)
    files = []
    for directory in ('payload', 'runtime', 'scripts', 'src', 'docs', 'licenses', 'tests', '.github'):
        files += [p for p in (ROOT / directory).rglob('*') if p.is_file() and '__pycache__' not in p.parts]
    files += [ROOT / n for n in ('README.md', 'LICENSE', 'THIRD_PARTY.md', 'profiles.json', 'install.py', 'requirements.txt', 'Install-Windows.cmd')]
    manifest = {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                for p in files if p.relative_to(ROOT).parts[0] in ('payload', 'runtime', 'scripts')}
    (ROOT / 'SHA256SUMS.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    files.append(ROOT / 'SHA256SUMS.json')
    name = DIST / 'udx710-usb-ethernet-v1.0.0.zip'
    with zipfile.ZipFile(name, 'w', zipfile.ZIP_DEFLATED) as z:
        for path in sorted(files):
            z.write(path, 'udx710-usb-ethernet/' + path.relative_to(ROOT).as_posix())
    digest = hashlib.sha256(name.read_bytes()).hexdigest()
    (DIST / 'SHA256SUMS.txt').write_text(f'{digest}  {name.name}\n', encoding='utf-8')
    print(name.name, name.stat().st_size, digest)


if __name__ == '__main__':
    main()
