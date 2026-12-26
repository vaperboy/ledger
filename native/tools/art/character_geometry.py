import json
import os
import sys

source, out = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(source, 'tools'))
import compose as reference

people = [p['key'].split('.', 1)[1] + '.calm' for p in json.load(open(os.path.join(source, 'SET.json')))['people']]
hats = ('fedora', 'cap', 'beanie', 'chef', 'moto', 'crown', 'tophat')


def flat(matrix):
    return [round(float(v), 4) for v in matrix.reshape(-1)]


numbers = {'stack': reference.STACK_ORDER, 'people': {}}
for person in people:
    glasses = reference.meta()['glasses.round']
    entry = {'glasses.round': flat(reference.glasses_matrix(reference.anchors(person), glasses['anchors'])[0]),
             'mask.silver': flat(reference.mask_matrix('silver', person)), 'scarf': flat(reference.scarf_matrix(person))}
    for hat in hats:
        entry['hat.' + hat] = flat(reference.hat_matrix(hat, person))
    numbers['people']['person.' + person] = entry
numbers['hair_colours'] = {name: [list(stop) for stop in stops] for name, stops in reference.HAIR_COLOURS.items()}
json.dump(numbers, open(out, 'w'), separators=(',', ':'), sort_keys=True)
