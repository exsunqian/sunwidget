#!/usr/bin/env python3
"""Recheck all alpha pixels and actual poster layout against the approved pack.
Private local source only. Optional local preview, never committed.
"""
from pathlib import Path
import argparse, hashlib, json, math, re
from PIL import Image, ImageDraw
ROOT=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser()
p.add_argument("--preview",type=Path)
args=p.parse_args()
root=ROOT/"App/Resources/GPTDayScenesPrivate/gptDragon"
catalog_raw=(root/"catalog.json").read_bytes()
catalog=json.loads(catalog_raw)
assert len(catalog["actions"])==20
swift=(ROOT/"Shared/GPTDaySceneAssets.swift").read_text()
assert hashlib.sha256(catalog_raw).hexdigest() in swift
widget=ROOT/"Widget/Resources/GPTDayScenesPrivate/gptDragon/catalog.json"
assert hashlib.sha256(widget.read_bytes()).hexdigest() in swift
bounds={i:tuple(map(int,(l,t,r,b))) for i,l,t,r,b in re.findall(r'"(\d\d)":\.init\((\d+),(\d+),(\d+),(\d+)\)',swift)}
assert len(bounds)==20
w,h,split=158,158,40
art=h-split
old_split=47.4
old_art=h-old_split
canvas=Image.new("RGB",(5*348,4*193),"#f6f5f8")
d=ImageDraw.Draw(canvas); n=0
for idx,a in enumerate(catalog["actions"]):
    ident=a["id"]; l,t,r,b=bounds[ident]
    union=[]
    for i in set(a["sequence"]):
        f=a["files"][i]; raw=(root/f["file"]).read_bytes()
        assert len(raw)==f["bytes"] and hashlib.sha256(raw).hexdigest()==f["sha256"]
        with Image.open(root/f["file"]) as im:
            assert im.size==(320,320) and im.mode=="RGBA"
            bb=im.getchannel("A").getbbox()
            if bb: union.append(bb); assert l<=bb[0] and t<=bb[1] and r>=bb[2] and b>=bb[3]
        n+=1
    actual=(min(v[0] for v in union),min(v[1] for v in union),max(v[2] for v in union),max(v[3] for v in union))
    if ident not in ("19","20"): assert actual==bounds[ident]
    im=Image.open(root/a["files"][a["posterIndex"]]["file"]).convert("RGBA")
    ox,oy=(idx%5)*348,(idx//5)*193
    for k,side in enumerate([old_art,min((w-4)*320/(r-l),(art-4)*320/(b-t))]):
        tile=Image.new("RGBA",(w,h),"#dcd8e2")
        td=ImageDraw.Draw(tile)
        td.text((w//2,14),"0.00",fill="#111111",anchor="mm")
        td.text((w//2,30),"Schedule",fill="#444444",anchor="mm")
        dx,dy=(0,0) if k==0 else ((160-(l+r)/2)*side/320,(160-(t+b)/2)*side/320)
        s=round(side)
        tile.alpha_composite(im.resize((s,s),Image.Resampling.LANCZOS),(round(w/2-s/2+dx),round((old_split+old_art/2 if k==0 else split+art/2)-s/2+dy)))
        canvas.paste(tile.convert("RGB"),(ox+k*166+8,oy+22))
        d.text((ox+k*166+8,oy+6),f"{ident} "+("OLD" if k==0 else "FIT"),fill="#222222")
    print(ident,actual,"zoom",round(min((w-4)*320/(r-l),(art-4)*320/(b-t))/old_art,3))
assert bounds["19"]==bounds["20"]
print("PASS",n,"unique authored frames; no alpha cropped, source hashes verified")
if args.preview: canvas.save(args.preview)
