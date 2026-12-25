from pathlib import Path
from PIL import Image,ImageDraw
from tempfile import TemporaryDirectory
import sys,subprocess,json
import render_anime as art
r = Path(sys.argv[1]).resolve() if len(sys.argv)>1 else Path.cwd()
(r/"Anime").mkdir(parents=True, exist_ok=True)
(r/"Source").mkdir(parents=True, exist_ok=True)
names=['Rat','Ox','Tiger','Rabbit','Dragon','Snake','Horse','Goat','Monkey','Rooster','Dog','Pig','Penguin','Otter']
for name in names:
 fn=getattr(art,name.lower(),None)
 if not fn:raise ValueError("missing source for "+name)
 f=r/'Source'/(name+'.svg');f.write_text(fn().svg())
 with TemporaryDirectory() as temporary:
  out=Path(temporary)/'source.png'
  subprocess.run(['inkscape',str(f),'-w','840','-h','800','--export-filename='+str(out)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True)
  im=Image.open(out).convert('RGBA')
  alpha=im.getchannel('A');bounds=alpha.getbbox();sprite=im.crop(bounds)
  k=min(328/sprite.width,320/sprite.height);sprite=sprite.resize((round(sprite.width*k),round(sprite.height*k)),Image.Resampling.LANCZOS)
  final=Image.new('RGBA',(384,384));final.alpha_composite(sprite,((384-sprite.width)//2,352-sprite.height))
  final.save(r/'Anime'/(name+'.png'),optimize=True)
sheet=Image.new('RGB',(5*196,3*210),'#efece8');p=ImageDraw.Draw(sheet)
for i,name in enumerate(names):
 f=r/'Anime'/(name+'.png')
 if not f.exists():continue
 icon=Image.open(f).convert('RGBA');icon.thumbnail((184,184),Image.Resampling.LANCZOS)
 x=i%5*196;y=i//5*210;sheet.paste(icon,(x+6,y),icon);p.text((x+9,y+184),name,fill='#524744')
sheet.save(r/'contact.jpg',quality=91)
