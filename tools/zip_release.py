# packs a build for upload: python zip_release.py <build folder> <zip file>
import sys, zipfile
from pathlib import Path
build, target = Path(sys.argv[1]), Path(sys.argv[2])
with zipfile.ZipFile(target, 'w', zipfile.ZIP_DEFLATED) as archive:
    for file in sorted(p for p in build.rglob('*') if p.is_file()):
        archive.write(file, file.relative_to(build).as_posix())
