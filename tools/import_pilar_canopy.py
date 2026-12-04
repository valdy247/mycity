"""Extract estimated tree crowns from Meta/WRI CHMv2 for MyCity.
Requires Python 3, numpy, scipy, rasterio. Reads only local map windows.
Source: https://registry.opendata.aws/dataforgood-fb-forestsv2/ (CC BY 4.0).
"""
import json, math, datetime
from pathlib import Path
import numpy as np
from scipy.ndimage import maximum_filter, gaussian_filter
import rasterio
from rasterio.windows import from_bounds
from rasterio.warp import transform

LAT, LON = 23.12115, -82.3664
BASE = "https://dataforgood-fb-data.s3.amazonaws.com/forests/v2/global/dinov3_global_chm_v2_ml3/chm/"
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game" / "pilar_canopy.json"
# Covers the 2.5 km square game map with a small margin.
bounds = (LON-0.0135, LAT-0.0125, LON+0.0135, LAT+0.0125)
def tile(lon, lat):
    return (int((lon+180)/360*1024),
            int((1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2*1024))
def quad(x,y):
    return "".join(str(((x>>i)&1)+2*((y>>i)&1)) for i in range(9,-1,-1))

def main():
    west,south,east,north=bounds
    x0,y0=tile(west,north)
    x1,y1=tile(east,south)
    mx,my=transform("EPSG:4326","EPSG:3857",[west,east],[south,north])
    points=[]
    covered=0
    errors=[]
    with rasterio.Env(GDAL_DISABLE_READDIR_ON_OPEN="EMPTY_DIR", AWS_NO_SIGN_REQUEST="YES", GDAL_HTTP_TIMEOUT="45"):
        for x in range(x0,x1+1):
            for y in range(y0,y1+1):
                key=quad(x,y)
                print("Reading canopy tile",key,flush=True)
                try:
                    with rasterio.open(BASE+key+".tif") as ds:
                        win=from_bounds(max(mx[0],ds.bounds.left),max(my[0],ds.bounds.bottom),
                                        min(mx[1],ds.bounds.right),min(my[1],ds.bounds.top),ds.transform).round_offsets().round_lengths()
                        raw=ds.read(1,window=win,masked=True).astype("float32")
                        a=raw.filled(0)
                        a[(a<0)|(a>60)|~np.isfinite(a)]=0
                        if not np.any(~np.ma.getmaskarray(raw)): raise ValueError("empty data")
                        tr=ds.window_transform(win)
                        scale=abs(tr.a)*math.cos(math.radians(LAT))
                        smooth=gaussian_filter(a,0.8)
                        peaks=(smooth==maximum_filter(smooth,size=5))&(smooth>=2.5)&(a>=3)
                        rows,cols=np.where(peaks)
                        xs,ys=rasterio.transform.xy(tr,rows,cols)
                        lons,lats=transform(ds.crs,"EPSG:4326",list(xs),list(ys))
                        for row,col,lon,lat in zip(rows,cols,lons,lats):
                            h=float(smooth[row,col])
                            r=max(2,min(10,int(5/scale)))
                            patch=a[max(0,row-r):row+r+1,max(0,col-r):col+r+1]
                            # Radius is an estimate, not a mapped trunk.
                            radius=float(np.clip(math.sqrt(np.count_nonzero(patch>=max(2,h*.48))/math.pi)*scale,1.1,6.0))
                            points.append((h,lat,lon,radius))
                        covered+=1
                except Exception as e:
                    errors.append(f"{key}: {e}")
    if not covered or not points:
        raise SystemExit("No canopy data retrieved; existing JSON preserved. "+"; ".join(errors))
    if errors:
        raise SystemExit("Partial coverage; existing JSON preserved. "+"; ".join(errors))
    # Height-prioritized suppression of nearby peaks, including tile seams.
    cells={}; result=[]
    for h,lat,lon,r in sorted(points,reverse=True):
        px=(lon-LON)*102400; pz=(lat-LAT)*110750
        k=(math.floor(px/4),math.floor(pz/4))
        if any((px-ox)**2+(pz-oz)**2<max(2.5,min(5,(r+rr)*.56))**2
               for dx in range(-2,3) for dz in range(-2,3)
               for ox,oz,rr in cells.get((k[0]+dx,k[1]+dz),[])): continue
        cells.setdefault(k,[]).append((px,pz,r))
        result.append(dict(lat=round(lat,7),lon=round(lon,7),height=round(h,2),radius=round(r,2)))
    payload=dict(source="Meta and WRI (2026), CHMv2; source imagery © Vantor; CC BY 4.0; estimated crown centers",
                 url="https://registry.opendata.aws/dataforgood-fb-forestsv2/", accessed=datetime.date.today().isoformat(),
                 bounds=bounds,trees=result)
    temp=OUT.with_suffix(".tmp")
    temp.write_text(json.dumps(payload,separators=(",",":")),encoding="utf-8")
    temp.replace(OUT)
    print(f"Saved {len(result)} estimated crowns to {OUT}")
if __name__=="__main__":
    main()
