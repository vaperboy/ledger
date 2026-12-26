#!/usr/bin/env python3
import glob
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CONTENT = os.path.join(ROOT, 'Engine', 'Sources', 'Simulation', 'Resources', 'Content')
MANIFEST = os.path.join(ROOT, 'App', 'Ledger', 'Resources', 'Content', 'art', 'character', 'characters.json')


def outfits(node, found):
    if isinstance(node, dict):
        if node.get('kind') == 'outfit':
            found.add(node['id'])
        for value in node.values():
            outfits(value, found)
    elif isinstance(node, list):
        for value in node:
            outfits(value, found)


def main():
    drawn = {key for key, cuts in json.load(open(MANIFEST))['outfits'].items() if cuts}
    found = set()
    for path in [os.path.join(CONTENT, 'cosmetics', 'gold_cosmetics.json'), os.path.join(CONTENT, 'boxes', 'events.json')] + sorted(glob.glob(os.path.join(CONTENT, 'season', 'season_*.json'))):
        outfits(json.load(open(path)), found)
    with open(os.path.join(CONTENT, 'cosmetics', 'undrawn.json'), 'w') as out:
        json.dump({'outfits': sorted(found - drawn)}, out, indent=1)
        out.write('\n')
    print(len(found - drawn), 'outfits without a drawing')


if __name__ == '__main__':
    main()
