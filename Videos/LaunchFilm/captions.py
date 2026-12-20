#!/usr/bin/env python3
"""Burn short word-timed Inter 600 captions; retain the clean audio stream."""
import argparse,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parent
p=argparse.ArgumentParser();p.add_argument('--format',choices=['16x9','9x16'],default='16x9');p.add_argument('--prepare-only',action='store_true');args=p.parse_args()
portrait=args.format=='9x16';W,H=(1080,1920) if portrait else (1920,1080)
words=json.loads((ROOT/'voice-timing.json').read_text())
# Correct recognizer tokens to the unchanged, approved spoken script.
fixed=[]
for w in words:
 w=w.copy()
 if w['text']=='Mac':
  w['text']='MacBook';w['end']=1.04
 elif w['text']=='book':continue
 if w['line']=='01' and w['text']=='is':w['text']='does'
 if w['line']=='04' and w['text']=='any':w['end']=10.01
 if w['line']=='04' and w['text']=='file.':w['start']=10.01
 if w['line']=='11':w['text']=w['text'].lower()
 if w['line']=='10' and w['text']=='drop':w['text']='Drop'
 fixed.append(w)
# Short groups stay whole while the active word alone turns lime.
group_sizes={'01':[2,3,3],'02':[2],'03':[3,3],'04':[3],'05':[2,2,3,1], '06':[2,3],'08':[3,2,2],'10':[1,3],'11':[2,2]}
byline={}
for w in fixed:byline.setdefault(w['line'],[]).append(w)
groups=[]
for line,sizes in group_sizes.items():
 ws=byline[line];cursor=0
 for n in sizes:
  groups.append(ws[cursor:cursor+n]);cursor+=n
 assert cursor==len(ws),(line,cursor,ws)
def stamp(t):
 centis=round(t*100);return f'{centis//360000}:{centis//6000%60:02}:{centis//100%60:02}.{centis%100:02}'
y=1470 if portrait else 1000;x=513 if portrait else 960
header=f'''[Script Info]
ScriptType: v4.00+
PlayResX: {W}
PlayResY: {H}
ScaledBorderAndShadow: yes
WrapStyle: 2

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Caption,Inter Film,{48 if portrait else 60},&H00FFFFFF,&H008CFFD4,&H100F0B0B,&H100F0B0B,0,0,0,0,100,100,0,0,3,16,0,5,108,162,0,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
'''
events=[]
for group in groups:
 for n,word in enumerate(group):
  text=' '.join(('{\\c&H8CFFD4&}' if i==n else '{\\c&HFFFFFF&}')+w['text'] for i,w in enumerate(group))
  events.append(f'Dialogue: 0,{stamp(word["start"])},{stamp(word["end"])},Caption,,0,0,0,,{{\\an5\\pos({x},{y})}}'+text)
ass=ROOT/f'renders/notchi-{args.format}-captions.ass';ass.write_text(header+'\n'.join(events)+'\n')
(ROOT/'review/caption-word-timing.json').write_text(json.dumps(fixed,indent=2)+'\n')
if args.prepare_only:print(ass);raise SystemExit()
source=ROOT/f'renders/notchi-{args.format}.mp4';out=ROOT/f'renders/notchi-{args.format}-captions.mp4'
cmd=['/opt/homebrew/bin/ffmpeg','-hide_banner','-i',str(source),'-vf',f'ass=filename={ass}:fontsdir={ROOT/"assets/caption-fonts"}', '-c:v','libx264','-preset','fast','-crf','23','-pix_fmt','yuv420p','-c:a','copy','-movflags','+faststart','-y',str(out)]
log=ROOT/f'review/captions-{args.format}-encode.log'
with log.open('w') as f:subprocess.run(cmd,stdout=f,stderr=f,check=True)
print(out)
