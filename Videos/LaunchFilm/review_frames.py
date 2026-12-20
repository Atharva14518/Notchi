#!/usr/bin/env python3
"""Chronological quarter-frame sheets for human visual review."""
import sys,re
from pathlib import Path
from PIL import Image,ImageDraw
p=Path(sys.argv[1]);files=sorted(p.glob('frame-*.png'),key=lambda x:float(re.search(r'-at-([0-9.]+)s',x.name).group(1)))
portrait=Image.open(files[0]).height>Image.open(files[0]).width
w,h=(270,502) if portrait else (480,292)
for page in range((len(files)+15)//16):
 canvas=Image.new('RGB',(w*4,h*4),'#191919');d=ImageDraw.Draw(canvas)
 for n,f in enumerate(files[page*16:(page+1)*16]):
  x=n%4*w;y=n//4*h;d.text((x+7,y+3),f.name,fill='white')
  im=Image.open(f).convert('RGB');im.thumbnail((w,h-22));canvas.paste(im,(x,y+22))
 canvas.save(p/f'review-page-{page:02}.jpg',quality=90)
print(len(files),'frames in chronological sheets')
