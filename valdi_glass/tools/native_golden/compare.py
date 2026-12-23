"""Compares two output directories of native_golden frame by frame: largest difference of one
channel, how many pixels differ, and where. Usage: compare.py <dir-a> <dir-b>"""
import os, sys
import numpy as np
from PIL import Image

a, b = sys.argv[1], sys.argv[2]
worst = 0
for name in sorted(f for f in os.listdir(a) if f.endswith('.png')):
    if not os.path.exists(f'{b}/{name}'):
        print(name, 'MISSING'); continue
    A = np.asarray(Image.open(f'{a}/{name}').convert('RGB')).astype(int)
    B = np.asarray(Image.open(f'{b}/{name}').convert('RGB')).astype(int)
    if A.shape != B.shape:
        print(name, 'SHAPE', A.shape, B.shape); continue
    d = np.abs(A - B).max(axis=2)
    ys, xs = np.nonzero(d)
    box = f' box x{xs.min()}-{xs.max()} y{ys.min()}-{ys.max()}' if len(ys) else ''
    print(f'{name}: max={d.max()} count={int((d > 0).sum())} over8={int((d > 8).sum())}{box}')
    worst = max(worst, int(d.max()))
print('worst max =', worst)
