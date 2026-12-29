"""Rebuild the two implicit lens volumes from the original signed distance fields.
Bundled data is ready to use. Only regenerating it needs NumPy and SciPy.
"""
from pathlib import Path
import numpy as np
from scipy import sparse
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.sparse.linalg import spsolve

root = Path(__file__).resolve().parents[1] / 'Assets'
for name in ['gemini','antigravity']:
    size=512
    dist=np.fromfile(root/f'{name}_sdf_rgba16f.bin',np.float16).reshape(size,size,4)[...,0].astype(float)
    # Poisson surface spanning the outline. z^2=h has a vertical tangent at the rim.
    d=gaussian_filter(dist,1.9)
    inside=d<0
    y,x=np.where(inside)
    ix=np.full(d.shape,-1)
    ix[inside]=np.arange(len(x))
    i=ix[inside]
    diag=np.zeros(len(x))
    rows,cols=[],[]
    for dy,dx in [(0,1),(0,-1),(1,0),(-1,0)]:
        j=ix[y+dy,x+dx]
        k=j>=0
        rows.append(i[k])
        cols.append(j[k])
        diag+=1
        # Cut-cell boundary at the subpixel zero crossing.
        diag[~k]+=d[(y+dy)[~k],(x+dx)[~k]]/np.maximum(0.00001,-d[inside][~k])
    rows=np.concatenate(rows)
    cols=np.concatenate(cols)
    lap=sparse.diags(diag,format='csr')-sparse.csr_matrix((np.ones(len(cols)),(rows,cols)),shape=(len(x),)*2)
    h=np.zeros_like(d)
    h[inside]=spsolve(lap,np.full(len(x),1.36/size**2))
    # Extend the slope beyond the silhouette for oblique rays.
    v,w=np.gradient(d*size)
    yy,xx=np.indices(d.shape)
    dd=np.maximum(d,0)*size
    length=np.maximum(0.001,np.hypot(v,w))
    inner=map_coordinates(h,[yy-(dd+5)*v/length,xx-(dd+5)*w/length],order=1)
    slope=np.maximum(0.009,inner*size/5)
    h[~inside]=(-d*slope-0.34*d**2)[~inside]
    h=gaussian_filter(h,2.2)
    hy,hx=np.gradient(h*size)
    print(name,len(x),h.max()**0.5,np.min(h),np.max(np.abs(hx)))
    tex=np.stack([h,hx,hy,d],axis=-1)
    assert np.isfinite(tex).all()
    tex.astype(np.float16).tofile(root/f'{name}_lens.bin')
