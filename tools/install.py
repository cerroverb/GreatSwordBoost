"""Puts a finished build of Great Sword Boost straight into the game, without a mod manager.

    python install.py               installs out/pkg
    python install.py --uninstall   takes every installed file out again

Works with the game open or closed, a running game picks the files up on its next start.
installed/manifest.json remembers what was written. Files that an older build left behind are removed, nothing else is touched.
A file that this tool replaces but did not write itself is kept in installed/backup and put back by --uninstall.
"""
import filecmp
import hashlib
import json
import os
import shutil
import sys

import paths

PACKAGE = paths.WORK + 'out/pkg/'
BACKUP = paths.WORK + 'installed/backup/'
MANIFEST = paths.WORK + 'installed/manifest.json'


def checksum(path):
    with open(path, 'rb') as file:
        return hashlib.sha256(file.read()).hexdigest()


def copy(source, target):
    os.makedirs(os.path.dirname(target), exist_ok=True)
    shutil.copyfile(source, target)


def package_files():
    for folder, _, names in os.walk(PACKAGE):
        for name in names:
            path = os.path.join(folder, name).replace('\\', '/')
            relative = path[len(PACKAGE):]
            if relative.startswith(('natives/', 'reframework/')):
                yield relative


def read_manifest():
    if not os.path.exists(MANIFEST):
        return {}
    with open(MANIFEST) as file:
        return json.load(file)


def write_manifest(files):
    os.makedirs(os.path.dirname(MANIFEST), exist_ok=True)
    with open(MANIFEST, 'w') as file:
        json.dump(files, file, indent=1)


def keep_other_file(relative, installed):
    """The first version of a file that came from somewhere else."""
    target = paths.GAME + relative
    ours = checksum(target) == installed.get(relative)
    if not ours and not os.path.exists(BACKUP + relative):
        copy(target, BACKUP + relative)
        print('kept a copy of', relative)


def remove_ours(files):
    """Takes out the files that are still as this tool wrote them and returns the changed ones."""
    changed = []
    for relative, written in files.items():
        target = paths.GAME + relative
        if not os.path.exists(target):
            continue
        if checksum(target) == written:
            os.remove(target)
        else:
            changed.append(relative)
    return changed


def install():
    installed = read_manifest()
    written, files = 0, {}
    for relative in package_files():
        source, target = PACKAGE + relative, paths.GAME + relative
        if not os.path.exists(target) or not filecmp.cmp(source, target, False):
            if os.path.exists(target):
                keep_other_file(relative, installed)
            copy(source, target)
            written += 1
        files[relative] = checksum(source)
    left_behind = {name: known for name, known in installed.items() if name not in files}
    remove_ours(left_behind)
    write_manifest(files)
    bad = [name for name in files if checksum(paths.GAME + name) != files[name]]
    print('written', written, 'removed', len(left_behind), 'checked', len(files), 'bad', bad)


def uninstall():
    installed = read_manifest()
    changed = remove_ours(installed)
    restored = 0
    for relative in installed:
        if relative not in changed and os.path.exists(BACKUP + relative):
            copy(BACKUP + relative, paths.GAME + relative)
            restored += 1
    write_manifest({name: installed[name] for name in changed})
    print('removed', len(installed) - len(changed), 'put back', restored, 'changed by something else and left', changed)


if __name__ == '__main__':
    uninstall() if '--uninstall' in sys.argv else install()
