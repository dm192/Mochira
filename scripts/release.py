"""Validate published release metadata before sending it to matrix builders."""
import json
import os
from build import targets, version

v = version(os.environ['TITLE'])
if os.environ['TAG'] not in (v, 'v'+v):
    raise SystemExit('Release tag must match its title')
rows = []
for key, path in targets().items():
    t = json.loads(path.read_text())
    if (t['distribution'], t['arch'], t['package']) != ('ubuntu','amd64','deb'):
        raise SystemExit('Missing CI runner for '+key)
    rows.append(dict(target=key, release=t['release']))
print('version='+v)
print('matrix='+json.dumps({'include':rows}))
