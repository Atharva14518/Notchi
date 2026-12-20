#!/usr/bin/env python3
"""Kinetic launch-film revision. Each format has its own layout, not a crop."""
import argparse, json, math
from pathlib import Path

ROOT=Path(__file__).resolve().parent
parser=argparse.ArgumentParser()
parser.add_argument('--format',choices=['16x9','9x16'],default='16x9')
args=parser.parse_args()
edit=json.loads((ROOT/'edit.json').read_text())
portrait=args.format=='9x16'
W,H=(1080,1920) if portrait else (1920,1080)
INK='#0B0B0F';CREAM='#F4F2E9';LIME='#D4FF8C'
D=edit['duration'];intro=edit['introDuration'];until=edit['introUntil']
(ROOT/'compositions').mkdir(exist_ok=True)
fonts='''@font-face{font-family:Notchi;src:url('assets/fonts/Poppins-Regular.ttf');font-weight:400}
@font-face{font-family:Notchi;src:url('assets/fonts/Poppins-Medium.ttf');font-weight:500}
@font-face{font-family:Notchi;src:url('assets/fonts/Poppins-SemiBold.ttf');font-weight:600}
@font-face{font-family:Notchi;src:url('assets/fonts/Poppins-Black.ttf');font-weight:900}'''
left=108 if portrait else 192
roll_height=170 if portrait else 190
base=f'''{fonts}
*{{box-sizing:border-box}}#root{{position:absolute;inset:0;background:{INK};color:{CREAM};font-family:Notchi;overflow:hidden}}
h1,p{{margin:0}}em{{font-style:normal;color:{LIME}}}
.label{{font-size:28px;font-weight:500;letter-spacing:3px;line-height:1.4}}
.mask{{overflow:hidden}}.word{{display:block}}
.hero{{position:absolute;left:{108 if portrait else 932}px;top:{650 if portrait else 126}px;width:{810 if portrait else 800}px;height:{820 if portrait else 810}px;overflow:hidden;border-radius:30px;background:{INK};box-shadow:0 24px 70px #00000026;transform-origin:50% 50%}}
.hero video{{position:absolute;inset:0;width:100%;height:100%;object-fit:contain;transform-origin:50% 55%}}
.copy{{position:absolute;left:{left}px;top:{260 if portrait else 226}px;width:{810 if portrait else 700}px}}
.headline .mask{{padding-bottom:16px;margin-bottom:-16px}}
.headline{{font-size:{106 if portrait else 122}px;font-weight:900;line-height:1.04;letter-spacing:-6px;margin-top:30px}}
.small-word{{font-size:56px;font-weight:500;letter-spacing:-2px;line-height:1.2}}
.route{{display:flex;align-items:center;gap:18px;margin-top:42px;font-size:40px;font-weight:600;letter-spacing:-1px}}
.format{{border:2px solid currentColor;border-radius:16px;padding:12px 21px;line-height:1.2}}
.brand-token{{position:absolute;left:{left}px;top:{1535 if portrait else 758}px;width:132px;height:132px;transform-origin:50% 100%}}
.footer-note{{position:absolute;left:{left}px;top:{1660 if portrait else 968}px;font-size:20px;letter-spacing:2px}}
'''
hosts=[]
def save(id,duration,body,script,extra=''):
    (ROOT/'compositions'/f'{id}.html').write_text(f'''<template><style>{base}{extra}</style>
<div id="root" data-composition-id="{id}" data-width="{W}" data-height="{H}">{body}</div>
<script>window.__timelines=window.__timelines||{{}};const tl=gsap.timeline({{paused:true}});{script}
window.__timelines['{id}']=tl;</script></template>''')
def host(id,start,duration):
    hosts.append(f'<div id="{id}" class="clip" data-composition-id="{id}" data-composition-src="compositions/{id}.html" data-start="{start}" data-duration="{duration}" data-width="{W}" data-height="{H}" data-track-index="1" data-track-kind="graphics"></div>')
def reveal(selector,at=0,delay=0):
    return f"tl.fromTo('{selector}',{{yPercent:112}},{{yPercent:0,duration:.52,stagger:{delay},ease:'power4.out'}},{at});"
def pop(selector,at=0):
    return f"tl.fromTo('{selector}',{{scale:.76,rotation:-7,opacity:0}},{{scale:1,rotation:0,opacity:1,duration:.62,ease:'back.out(1.4)'}},{at});"

# Intro: notch as a typographic prop; no invented app screen.
body='''<div id="intro-cream" class="full-bg"></div><div id="intro-copy"><div class="mask"><div id="macbook" class="opening-kicker">Your MacBook</div></div><div class="mask"><div id="notch-word" class="opening-title">has a notch.</div></div></div>
<div id="notch-prop" data-layout-ignore></div><div id="nothing-copy"><div class="opening-kicker">It does</div><div class="mask"><div id="nothing-word" class="opening-title">nothing.</div></div></div>
<div id="until-bg" class="full-bg"></div><div id="until-word">Until</div><div id="now-bg" class="full-bg"></div><div id="now-word">now.</div><img id="hello-logo" src="assets/notchi-icon.svg" width="164" height="164" alt="Notchi logo">'''
code=reveal('#macbook',0)+reveal('#notch-word',.32)
code+="tl.fromTo('#notch-prop',{scaleX:.7,y:-70},{scaleX:1,y:0,duration:.6,ease:'power4.out'},.07);"
code+="tl.to('#intro-copy',{y:-24,autoAlpha:0,duration:.22,ease:'power3.in'},2.0);tl.fromTo('#nothing-copy',{opacity:0},{opacity:1,duration:.12},2.24);"+reveal('#nothing-word',2.24)
code+=f"tl.to('#nothing-copy',{{autoAlpha:0,duration:.12}},{until});tl.fromTo('#until-bg',{{xPercent:-100}},{{xPercent:0,duration:.28,ease:'power4.out'}},{until});tl.fromTo('#until-word',{{scale:1.18,opacity:0}},{{scale:1,opacity:1,duration:.34,ease:'power4.out'}},{until});"
code+="tl.to('#until-word',{autoAlpha:0,duration:.1},4.6455);tl.fromTo('#now-bg',{yPercent:100},{yPercent:0,duration:.23,ease:'power4.out'},4.6455);tl.fromTo('#now-word',{scale:1.5,opacity:0},{scale:1,opacity:1,duration:.38,ease:'power4.out'},4.6455);"+pop('#hello-logo',4.72)
extra=f'''#root{{color:{INK}}}.full-bg{{position:absolute;inset:0}}#intro-cream,#now-bg{{background:{CREAM}}}#now-bg{{background:{LIME}}}#until-bg{{background:{INK}}}
#intro-copy,#nothing-copy{{position:absolute;left:{left}px;top:{700 if portrait else 345}px;width:{810 if portrait else 1500}px}}
.opening-kicker{{font-size:{68 if portrait else 80}px;font-weight:500;line-height:1.2;letter-spacing:-3px;margin-bottom:18px}}
.opening-title{{font-size:{116 if portrait else 172}px;font-weight:900;line-height:1.3;letter-spacing:-8px}}
#notch-prop{{position:absolute;top:0;left:{W/2-170}px;width:340px;height:100px;background:{INK};border-radius:0 0 36px 36px;transform-origin:50% 0}}
#until-word,#now-word{{position:absolute;left:{left}px;top:{680 if portrait else 240}px;font-size:{175 if portrait else 330}px;font-weight:900;line-height:1.25;letter-spacing:-14px}}#until-word{{color:{CREAM}}}
#hello-logo{{background:{INK};padding:18px;border-radius:38px;position:absolute;left:{720 if portrait else 1500}px;top:{1100 if portrait else 720}px}}'''
save('intro',intro,body,code,extra);host('intro',0,intro)

# Six real screen recordings. Type animations sit beside the actual application UI.
for s in edit['scenes']:
    id=s['id'];d=s['duration']
    dark=id in ('compress','send')
    bg=INK if dark else (LIME if id in ('hover','convert') else CREAM)
    fg=CREAM if dark else INK
    titles={'hover':['Hover.','It opens.'],'drop':['Drop','anything.'],'compress':['Compress.'],'convert':['Convert','it.'],'extract':['Extract','text.'],'send':['Send','anywhere.']}
    body=f'<div class="copy"><div class="label">{s["label"]}</div><h1 class="headline">'
    for n,t in enumerate(titles[id]):
        cls='small-word' if id=='hover' and n==1 else ''
        body+=f'<div class="mask"><span id="{id}-word-{n}" class="word {cls}">{t}</span></div>'
    body+='</h1>'
    if s.get('detail'):
        a,b=s['detail'].split(' → ')
        body+=f'<div class="route"><div id="{id}-from" class="format">{a}</div><span id="{id}-arrow">→</span><div id="{id}-to" class="format">{b}</div></div>'
    body+='</div>'
    body+=f'<div id="{id}-hero" class="hero" data-layout-allow-overflow><video id="{id}-video" class="clip" data-start="0" data-duration="{d}" data-track-index="0" src="assets/prepared/{id}.mp4" muted playsinline></video></div>'
    if id!='compress':body+=f'<img id="{id}-mascot" class="brand-token" src="assets/notchi-icon.svg" alt="Notchi logo">'
    code=f"tl.fromTo('.label',{{opacity:0,x:-20}},{{opacity:.65,x:0,duration:.28,ease:'power3.out'}},0);"
    for n in range(len(titles[id])):
        at=1.7 if id=='hover' and n==1 else .03+n*.12
        code+=reveal(f'#{id}-word-{n}',at)
    code+=f"tl.fromTo('#{id}-hero',{{x:150,scale:.95,rotation:2,opacity:0}},{{x:0,scale:1,rotation:0,opacity:1,duration:.58,ease:'power4.out'}},.02);"
    code+=f"tl.fromTo('#{id}-video',{{scale:1,x:0,y:0}},{{scale:{1.1 if id=='compress' else 1.035},x:0,y:{-26 if id=='compress' else -8},duration:{d-.25},ease:'power1.inOut'}},.15);"
    if id!='compress':
        code+=pop(f'#{id}-mascot',.18)
        code+=f"tl.to('#{id}-mascot',{{y:-24,rotation:5,duration:.34,ease:'power2.out'}},{min(1.3,d-1)});tl.to('#{id}-mascot',{{y:0,rotation:0,duration:.5,ease:'bounce.out'}},{min(1.64,d-.66)});"
    if s.get('detail'):
        code+=pop(f'#{id}-from',.3)+reveal(f'#{id}-arrow',.52)+pop(f'#{id}-to',.75)
        # One format card flips on "tap", while the real conversion remains visible.
        if id=='convert':code+="tl.to('#convert-to',{y:-12,rotation:4,duration:.18,ease:'power2.out'},1.58);tl.to('#convert-to',{y:0,rotation:0,duration:.35,ease:'back.out(1.5)'},1.76);"
    extra=f'#root{{background:{bg};color:{fg}}}'
    if bg==LIME:extra+=f'.brand-token{{background:{INK};padding:16px;border-radius:30px}}'
    if id=='compress':
        at=s['numberAt'];before=s['beforeAt']
        body+='''<div id="weight" class="weight"><div id="weight-roll"><div class="weight-row">105<span class="unit">MB</span></div><div class="weight-row">2.1<span class="unit">MB</span></div></div></div><div id="saved" class="saved"><span id="save-count">98</span>% smaller</div><div id="size-proof" class="size-proof">105 MB → 2.1 MB</div>'''
        code+=f"tl.fromTo('#weight',{{opacity:0,y:30}},{{opacity:1,y:0,duration:.45,ease:'power4.out'}},{before});tl.to('#weight-roll',{{y:-{roll_height},duration:.66,ease:'power4.inOut'}},{at});"
        code+=f"tl.to('#compress-hero',{{scale:1.045,duration:.2,ease:'power3.out'}},{at});tl.to('#compress-hero',{{scale:1,duration:.5,ease:'power3.out'}},{at+.2});tl.fromTo('#saved',{{scale:.72,rotation:-4,opacity:0}},{{scale:1,rotation:0,opacity:1,duration:.55,ease:'back.out(1.5)'}},{at+.22});const count={{value:0}};tl.to(count,{{value:98,duration:.6,ease:'power3.out',onUpdate:()=>{{document.getElementById('save-count').textContent=Math.round(count.value)}}}},{at+.22});tl.fromTo('#size-proof',{{opacity:0,y:16}},{{opacity:1,y:0,duration:.4,ease:'power3.out'}},{at+.42});"
        extra+=f'''.headline{{font-size:{88 if portrait else 98}px;letter-spacing:-5px}}.weight{{position:absolute;left:{left}px;top:{1460 if portrait else 470}px;width:700px;height:190px;overflow:hidden}}.weight-row{{height:190px;display:flex;align-items:baseline;font-size:166px;font-weight:900;line-height:190px;letter-spacing:-9px}}.unit{{font-size:47px;font-weight:500;letter-spacing:-2px;margin-left:20px}}.saved{{position:absolute;left:{left}px;top:{1690 if portrait else 710}px;background:{LIME};color:{INK};padding:15px 28px;border-radius:100px;font-size:39px;font-weight:600;letter-spacing:-1.5px;transform-origin:20% 50%}}.size-proof{{position:absolute;left:{left}px;top:{1800 if portrait else 817}px;font-size:28px;color:#A29DBF}}'''
    if portrait:
        # Reels safe region: x=108...918, y=192...1536. Footage is re-laid out,
        # never obtained by cropping the landscape output.
        hero_top=690 if s.get('detail') else (565 if id=='hover' else 590)
        if id=='compress':hero_top=670
        extra+=f'''.copy{{top:240px;width:790px}}.hero{{left:108px;top:{hero_top}px;width:790px;height:800px}}
.brand-token{{left:780px;top:240px;width:106px;height:106px}}'''
        if id=='compress':
            extra+='''.weight{top:435px;width:470px;height:170px}.weight-row{height:170px;font-size:138px;line-height:170px}.unit{font-size:38px;margin-left:16px}.saved{left:600px;top:476px;padding:14px 20px;font-size:28px;letter-spacing:-1px}.size-proof{top:596px}'''
    save(id,d,body,code,extra);host(id,s['start'],d)

# Recap uses a feature orbit, echoing the reference's revolving month labels.
body=f'<div id="orbit"><img id="recap-logo" src="assets/notchi-icon.svg" width="210" height="210" alt="Notchi logo">'
labels=['Hover','Drop','Compress','Convert','Extract text','Send']
for n,label in enumerate(labels):
    angle=math.radians(-90+n*60)
    x=(290 if portrait else 510)*math.cos(angle)
    y=(390 if portrait else 300)*math.sin(angle)
    body+=f'<div id="feature-{n}" class="feature" style="left:{x}px;top:{y}px"><span>✓</span> {label}</div>'
body+='</div>'
code=pop('#recap-logo',0)
for n in range(6):
    code+=f"tl.fromTo('#feature-{n}',{{scale:.8,opacity:0,y:30,rotation:-5}},{{scale:1,opacity:1,y:0,rotation:0,duration:.4,ease:'back.out(1.3)'}},{.06+n*.22});"
code+=f"tl.to('#orbit',{{scale:.82,rotation:-4,duration:.4,ease:'power3.in'}},{edit['recapDuration']-.4});"
extra=f'''#root{{background:{LIME};color:{INK}}}#orbit{{position:absolute;left:50%;top:{920 if portrait else 540}px;width:0;height:0;transform-origin:0 0}}#recap-logo{{position:absolute;left:-125px;top:-125px;width:250px;height:250px;background:{INK};padding:24px;border-radius:58px}}.feature{{position:absolute;white-space:nowrap;font-size:{34 if portrait else 50}px;font-weight:600;letter-spacing:-1px;transform:translate(-50%,-50%)}}.feature span{{font-size:30px;margin-right:8px}}'''
save('recap',edit['recapDuration'],body,code,extra);host('recap',edit['recapStart'],edit['recapDuration'])

# End lockup: unchanged SVG, early-access CTA, no domain.
follow=edit['endFollow']
body='''<div id="end-lockup"><img id="end-logo" src="assets/notchi-icon.svg" width="210" height="210" alt="Notchi logo"><div id="end-wordmark">notchi</div></div><div id="end-tagline"><span id="drop-it">Drop it.</span> <em id="done">Done.</em></div><div id="end-follow">Follow for early access<div id="end-handle">@TooFarButJustIn</div></div>'''
code=pop('#end-logo',0)+reveal('#end-wordmark',.02)
code+=f"tl.fromTo('#drop-it',{{opacity:0,y:24}},{{opacity:1,y:0,duration:.4,ease:'power4.out'}},{edit['endDrop']});tl.fromTo('#done',{{opacity:0,scale:1.25}},{{opacity:1,scale:1,duration:.4,ease:'power4.out'}},1.59);tl.fromTo('#end-follow',{{y:26,opacity:0}},{{y:0,opacity:1,duration:.52,ease:'power4.out'}},{follow});"
extra=f'''#end-lockup{{position:absolute;left:{180 if portrait else 560}px;top:{570 if portrait else 230}px;display:flex;align-items:center;gap:46px}}#end-wordmark{{font-size:148px;font-weight:900;letter-spacing:-8px;line-height:1.4}}#end-tagline{{position:absolute;left:{left}px;top:{900 if portrait else 520}px;width:{810 if portrait else 1536}px;text-align:center;font-size:70px;font-weight:600;letter-spacing:-3px}}#drop-it,#done{{display:inline-block}}#end-follow{{position:absolute;left:{left}px;top:{1120 if portrait else 704}px;width:{810 if portrait else 1536}px;text-align:center;font-size:30px;line-height:1.5;color:#A29DBF}}#end-handle{{color:{CREAM};font-size:40px;font-weight:500;margin-top:18px}}'''
save('end',edit['endDuration'],body,code,extra);host('end',edit['endStart'],edit['endDuration'])
root=f'''<!doctype html><html lang="en"><head><meta charset="UTF-8"><meta name="viewport" content="width={W},height={H}"><title>Notchi — kinetic launch film</title><script src="assets/gsap.min.js"></script><style>html,body{{margin:0;width:{W}px;height:{H}px;overflow:hidden;background:{INK}}}#film{{position:absolute;inset:0}}</style></head><body><div id="film" data-composition-id="film" data-width="{W}" data-height="{H}" data-start="0" data-duration="{D}" data-fps="60">{''.join(hosts)}<audio id="soundtrack" class="clip" data-start="0" data-duration="{D}" data-track-index="2" data-volume="1" src="assets/soundtrack.wav"></audio></div><script>window.__timelines=window.__timelines||{{}};window.__timelines.film=gsap.timeline({{paused:true}});</script></body></html>'''
(ROOT/'index.html').write_text(root)
(ROOT/'format.json').write_text(json.dumps({'format':args.format,'width':W,'height':H,'fps':60,'duration':D},indent=2)+'\n')
print(f'Built kinetic {args.format}: {W}×{H}, {D} seconds; six real clips')
