import json
import os
import sys

import numpy as np
from PIL import Image

source, jobs_path, out = sys.argv[1], sys.argv[2], sys.argv[3]
sys.path.insert(0, os.path.join(source, 'tools'))
import compose as reference

os.makedirs(out, exist_ok=True)
for index, job in enumerate(json.load(open(jobs_path))):
    rgb, a = reference.compose(**job)
    picture = reference.to_rgba_image(rgb, a).convert('RGBa').resize((256, 282), Image.BOX).convert('RGBA')
    picture.save(os.path.join(out, 'character-ref-%d.png' % index), optimize=True)
