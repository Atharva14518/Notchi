#!/usr/bin/env python3
"""One format switch re-lays out each scene; portrait is not a landscape crop."""
import argparse, json
from pathlib import Path

ROOT=Path(__file__).resolve().parent
parser=argparse.ArgumentParser();parser.add_argument('--format',choices=['16x9','9x16'],default='16x9')
args=parser.parse_args();edit=json.loads((ROOT/'edit.json').read_text());portrait=args.format=='9x16'
W,H=(1080,1920) if portrait else (1920,1080)
D=edit['duration'];intro_duration=edit['introDuration'];until=edit['introUntil']
(ROOT/'compositions').mkdir(exist_ok=True)
fonts='''@font-face{font-family:Notchi;src:url('assets/fonts/Poppins-Regular.ttf');font-weight:400}
@font-face{font-family:Notchi;src:url('assets/fonts/Poppins-Medium.ttf');font-weight:500}
@font-face{font-family:Notchi;src:url('assets/fonts/Poppins-SemiBold.ttf');font-weight:600}
@font-face{font-family:Notchi;src:url('assets/fonts/Poppins-Black.ttf');font-weight:900}'''
base=f'''{fonts}
*{{box-sizing:border-box}} #root{{position:absolute;inset:0;background:#0B0B0F;color:#F4F2FF;font-family:Notchi}}
em{{font-style:normal;color:#D4FF8C}} .label{{color:#A29DBF;font-size:16px;font-weight:500;letter-spacing:4px;line-height:1.4}}
.headline{{font-size:{76 if portrait else 78}px;font-weight:600;line-height:1.15;letter-spacing:-3.5px;margin:30px 0 0}}
.copy{{position:absolute;left:{108 if portrait else 192}px;top:{230 if portrait else 252}px;width:{810 if portrait else 620}px}}
.hero{{position:absolute;left:{108 if portrait else 920}px;top:{570 if portrait else 134}px;width:{810 if portrait else 800}px;height:{820.125 if portrait else 810}px;overflow:hidden;border-radius:24px;background:#0B0B0F;box-shadow:0 24px 75px #00000048}}
.hero video{{position:absolute;inset:0;width:100%;height:100%;object-fit:contain;transform-origin:50% 58%}}
.detail{{font-size:28px;color:#A29DBF;font-weight:400;letter-spacing:0;line-height:1.4;margin-top:38px}}
.proof{{position:absolute;left:{108 if portrait else 192}px;top:{1420 if portrait else 622}px;line-height:1.2}}
.percent{{font-size:{66 if portrait else 98}px;font-weight:600;color:#D4FF8C;letter-spacing:-4px}}
.smaller{{font-size:28px;letter-spacing:0;color:#F4F2FF;margin-left:14px;font-weight:400}}
.sizes{{font-size:28px;color:#A29DBF;margin-top:16px;letter-spacing:0}}
.bar{{width:310px;height:3px;background:#F4F2FF20;margin-top:25px;overflow:hidden}}.bar-fill{{height:3px;width:100%;background:#D4FF8C;transform-origin:left}}
'''
hosts=[]
def save_scene(id,duration,body,script,extra=''):
    (ROOT/'compositions'/f'{id}.html').write_text(f'''<template><style>{base}{extra}</style>
<div id="root" data-composition-id="{id}" data-width="{W}" data-height="{H}">{body}</div>
<script>window.__timelines=window.__timelines||{{}};const tl=gsap.timeline({{paused:true}});{script}
window.__timelines['{id}']=tl;</script></template>''')
def host(id,start,duration):
    hosts.append(f'<div id="{id}" class="clip" data-composition-id="{id}" data-composition-src="compositions/{id}.html" data-start="{start}" data-duration="{duration}" data-width="{W}" data-height="{H}" data-track-index="1" data-track-kind="graphics"></div>')

opening=f'''<div id="intro-notch" style="position:absolute;left:{W//2-150}px;top:0;width:300px;height:62px;border-radius:0 0 24px 24px;background:#020204;border:1px solid #1C1A24;border-top:0" data-layout-ignore></div>
<div id="opening-one" class="clip" data-start="0" data-duration="{until}" data-track-index="1"><div id="intro-line-one" class="intro-text">Your notch<br>does nothing.</div></div>
<div id="opening-two" class="clip" data-start="{until}" data-duration="{intro_duration-until}" data-track-index="1"><div id="intro-line-two" class="intro-text">Until <em>now.</em></div></div>'''
save_scene('intro',intro_duration,opening,f"tl.fromTo('#intro-notch',{{scaleX:.92,opacity:.6}},{{scaleX:1,opacity:1,duration:.65,ease:'power3.out'}},0);tl.fromTo('#intro-line-one',{{y:20,opacity:1}},{{y:0,opacity:1,duration:.57,ease:'power3.out'}},0);tl.fromTo('#intro-line-two',{{y:20,opacity:0,scale:.98}},{{y:0,opacity:1,scale:1,duration:.52,ease:'power3.out'}},{until});",
f'.intro-text{{position:absolute;left:{108 if portrait else 192}px;top:{575 if portrait else 390}px;width:{810 if portrait else 1440}px;font-size:{86 if portrait else 108}px;line-height:1.18;letter-spacing:-4px;font-weight:600}}')
host('intro',0,intro_duration)

for s in edit['scenes']:
    id=s['id'];d=s['duration']
    detail=f'<p class="detail">{s["detail"]}</p>' if s.get('detail') else ''
    body=f'''<div class="copy"><div id="{id}-copy"><div class="label">{s['label']}</div><h1 class="headline">{s['title']}</h1>{detail}</div></div>
<div class="hero" data-layout-allow-overflow><video id="{id}-video" class="clip" data-start="0" data-duration="{d}" data-track-index="0" src="assets/prepared/{id}.mp4" muted playsinline></video></div>'''
    code=f"tl.fromTo('#{id}-copy',{{y:20,opacity:0}},{{y:0,opacity:1,duration:{.54+len(id)*.01},ease:'power3.out'}},.10);"
    code+=f"tl.fromTo('#{id}-video',{{scale:1,x:0,y:0}},{{scale:{s['camera']},x:0,y:{-28 if id=='compress' else -8},duration:{d-.25},ease:'power1.inOut'}},.12);"
    if s.get('percent'):
        body+=f'''<div class="proof"><div id="compress-before" style="position:absolute;left:0;top:0;font-size:64px;white-space:nowrap">105 MB</div><div id="{id}-proof"><span id="savings-number" class="percent">98%</span><span class="smaller">smaller</span><div class="sizes">{s['proof']}</div><div class="bar"><div class="bar-fill" id="compress-bar"></div></div></div></div>'''
        at=s['proofAt']
        code+=f"tl.fromTo('#compress-before',{{y:18,opacity:0}},{{y:0,opacity:1,duration:.5,ease:'power3.out'}},{s.get('beforeAt',1.4)});tl.to('#compress-before',{{opacity:0,duration:.12}},{at}-.12);const counter={{value:0}};tl.fromTo('#compress-proof',{{y:18,opacity:0}},{{y:0,opacity:1,duration:.55,ease:'power3.out'}},{at});tl.to(counter,{{value:98,duration:.65,ease:'power3.out',onUpdate:()=>{{document.getElementById('savings-number').textContent=Math.round(counter.value)+'%'}}}},{at});tl.fromTo('#compress-bar',{{scaleX:0}},{{scaleX:.98,duration:.65,ease:'power3.out'}},{at});"
    save_scene(id,d,body,code);host(id,s['start'],d)

recap='<div class="recap-label label">RIGHT THERE.</div><div class="recap-grid">'
for n,label in enumerate(['Hover','Drop','Compress','Convert','Extract text','Send']):
    recap+=f'<div id="recap-{n}" class="recap-item"><span class="check">✓</span> {label}</div>'
recap+='</div>'
code=''
for n in range(6):code+=f"tl.fromTo('#recap-{n}',{{y:20,opacity:0}},{{y:0,opacity:1,duration:{.48+(n%3)*.03},ease:'power3.out'}},{.16+n*.4});"
save_scene('recap',edit['recapDuration'],recap,code,f'.recap-label{{position:absolute;left:{108 if portrait else 382}px;top:{480 if portrait else 270}px}}.recap-grid{{position:absolute;left:{108 if portrait else 382}px;top:{580 if portrait else 380}px;width:{810 if portrait else 1156}px;display:grid;grid-template-columns:1fr 1fr;gap:46px 90px}}.recap-item{{font-size:42px;font-weight:500;white-space:nowrap}}.check{{color:#A29DBF;margin-right:12px}}')
host('recap',edit['recapStart'],edit['recapDuration'])

follow=edit['endFollow']
end=f'''<div class="end-lockup"><img id="end-logo" src="assets/notchi-icon.svg" width="148" height="148" alt="Notchi logo"><div class="end-wordmark">notchi</div></div><div id="end-tagline" class="end-tagline">Drop it. <em>Done.</em></div><div id="end-follow" class="end-follow">Follow for early access<div class="end-handle">@TooFarButJustIn</div></div>'''
save_scene('end',edit['endDuration'],end,f"tl.fromTo('#end-logo',{{scale:.90,opacity:0}},{{scale:1,opacity:1,duration:.65,ease:'back.out(1.15)'}},.02);tl.fromTo('.end-wordmark',{{y:20,opacity:0}},{{y:0,opacity:1,duration:.61,ease:'power3.out'}},.10);tl.fromTo('#end-tagline',{{y:20,opacity:0}},{{y:0,opacity:1,duration:.56,ease:'power3.out'}},{edit.get('endDrop',.95)});tl.fromTo('#end-follow',{{y:20,opacity:0}},{{y:0,opacity:1,duration:.58,ease:'power3.out'}},{follow});",
f'.end-lockup{{position:absolute;left:{250 if portrait else 626}px;top:{590 if portrait else 290}px;display:flex;align-items:center;gap:38px}} .end-wordmark{{font-size:110px;line-height:1.2;font-weight:900;letter-spacing:-5px}}.end-tagline{{position:absolute;left:{108 if portrait else 192}px;top:{865 if portrait else 510}px;width:{810 if portrait else 1536}px;text-align:center;font-size:48px;letter-spacing:-1px;font-weight:500}}.end-follow{{position:absolute;left:{108 if portrait else 192}px;top:{1030 if portrait else 660}px;width:{810 if portrait else 1536}px;text-align:center;font-size:28px;font-weight:400;color:#A29DBF;line-height:1.5}}.end-handle{{color:#F4F2FF;font-weight:500;font-size:34px;margin-top:18px}}')
host('end',edit['endStart'],edit['endDuration'])
root=f'''<!doctype html><html lang="en"><head><meta charset="UTF-8"><meta name="viewport" content="width={W},height={H}"><title>Notchi — launch film base</title><script src="assets/gsap.min.js"></script><style>html,body{{margin:0;width:{W}px;height:{H}px;overflow:hidden;background:#0B0B0F}}#film{{position:absolute;inset:0}}</style></head><body>
<div id="film" data-composition-id="film" data-width="{W}" data-height="{H}" data-start="0" data-duration="{D}" data-fps="60">
{''.join(hosts)}<audio id="soundtrack" class="clip" data-start="0" data-duration="{D}" data-track-index="2" data-volume="1" src="assets/soundtrack.wav"></audio></div>
<script>window.__timelines=window.__timelines||{{}};window.__timelines.film=gsap.timeline({{paused:true}});</script></body></html>'''
(ROOT/'index.html').write_text(root)
(ROOT/'format.json').write_text(json.dumps({'format':args.format,'width':W,'height':H,'fps':60,'duration':D},indent=2)+'\n')
print(f'Built {args.format}: {W}×{H}, {D} seconds, real clips only')
