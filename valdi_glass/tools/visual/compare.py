import sys, numpy as np
from PIL import Image
a, b = sys.argv[1], sys.argv[2]
names = ['tab0','tab1','tab2','tab3','tab4','sheet','alert','popover','scrolled','desktop']
for n in names:
    try:
        A = np.asarray(Image.open(f'{a}/{n}.png').convert('RGB')).astype(int)
        B = np.asarray(Image.open(f'{b}/{n}.png').convert('RGB')).astype(int)
    except FileNotFoundError as e:
        print(n, 'MISSING'); continue
    if A.shape != B.shape: print(n, 'SHAPE', A.shape, B.shape); continue
    d = np.abs(A - B).max(axis=2)
    ys, xs = np.nonzero(d)
    m = d.copy()
    if n != 'desktop': m[787:826, :] = 0   # the dock's selected lens jitters
    box = f' box y{ys.min()}-{ys.max()} x{xs.min()}-{xs.max()}' if len(ys) else ''
    print(f'{n}: all max={d.max()} count={int((d>0).sum())}{box} | outside dock rows max={m.max()} count={int((m>0).sum())}')
