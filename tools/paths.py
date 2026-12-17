"""The folders of this PC that the build tools need. They are set in paths.json next to this file."""
import json
import os

WORK = os.path.dirname(os.path.abspath(__file__)).replace('\\', '/') + '/'
with open(WORK + 'paths.json', encoding='utf-8') as settings:
    _folders = json.load(settings)
REPO, GAME, BETA, MODS = (_folders[name].rstrip('/') + '/' for name in ('repo', 'game', 'beta', 'fluffy_mods'))

if __name__ == '__main__':          # for release.sh: python paths.py REPO
    import sys
    print(globals()[sys.argv[1]])
