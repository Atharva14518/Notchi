#!/usr/bin/env python3
"""Normalize editable narration lines, lay out a 40 s base, and mix stems."""
from pathlib import Path
import json, subprocess, re
import numpy as np

ROOT=Path(__file__).resolve().parent
FF='/opt/homebrew/bin/ffmpeg'
SR=48000
IDS=['01','02','03','04','05','06','08','10','11']

def decode(path):
    return np.frombuffer(subprocess.check_output([FF,'-v','error','-i',str(path),'-ac','2','-ar',str(SR),'-f','f32le','-']),np.float32).reshape(-1,2).copy()

def save(path,data):
    subprocess.run([FF,'-v','error','-f','f32le','-ar',str(SR),'-ac','2','-i','-','-c:a','pcm_s16le','-y',str(path)],input=data.astype(np.float32).tobytes(),check=True)

def measure(path):
    run=subprocess.run([FF,'-hide_banner','-i',str(path),'-af','loudnorm=I=-14:TP=-1.2:LRA=7:print_format=json','-f','null','-'],stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,text=True,check=True)
    return json.JSONDecoder().raw_decode(run.stderr[run.stderr.rfind('{'):])[0]

def main():
    voice=ROOT/'assets/voice';norm=voice/'normalized';norm.mkdir(exist_ok=True)
    lines={};dur={}
    for id in IDS:
        data=decode(voice/f'{id}.wav');level=np.max(np.abs(data),axis=1)
        active=np.flatnonzero(level>0.002)
        if not len(active):raise ValueError('Empty narration '+id)
        data=data[max(0,active[0]-int(.025*SR)):min(len(data),active[-1]+int(.06*SR))]
        count=min(int(.01*SR),len(data)//2)
        data[:count]*=np.linspace(0,1,count)[:,None];data[-count:]*=np.linspace(1,0,count)[:,None]
        raw=norm/f'{id}-trim.wav';save(raw,data)
        target=norm/f'{id}.wav'
        subprocess.run([FF,'-v','error','-i',str(raw),'-af','highpass=f=70,loudnorm=I=-16:TP=-6:LRA=7','-ar',str(SR),'-ac','2','-y',str(target)],check=True)
        lines[id]=decode(target);dur[id]=len(lines[id])/SR
    intro=dur['01']+.55+dur['02']+.6
    slots={'hover':max(3.4,dur['03']+.6),'drop':max(3,dur['04']+.6),
           'compress':max(6.4,dur['05']+.6),'convert':max(3.7,dur['06']+.6),
           'extract':3.5,'send':max(4.5,dur['08']+.6),'recap':3}
    ending=dur['10']+.55+dur['11']+2.5
    # Silent extraction shows the fifth real clip without inventing a scan VO.
    total=intro+sum(slots.values())+ending
    slots['extract']+=40-total
    if slots['extract']<2.5:raise ValueError('Voice exceeds the 40-second base timing')
    edit=json.loads((ROOT/'edit.json').read_text());edit['duration']=40
    edit['introDuration']=intro;edit['introUntil']=dur['01']+.55
    edit['endDuration']=ending;edit['endFollow']=dur['10']+.55
    edit['voice']={'engine':'Kokoro-82M','voice':'af_heart','speed':.75,'pronunciation':'NOTCH-ee','lines':[]}
    placements={'01':0,'02':edit['introUntil']};cursor=intro
    for scene in edit['scenes']:
        id=scene['id'];scene['start']=cursor;scene['duration']=slots[id]
        scene['camera']=1.075 if id=='compress' else min(scene['camera'],1.035)
        if id=='hover':scene.update({'cropHeight':668,'in':.35,'startHold':1.25,'take':max(.5,slots[id]-1.25)})
        if id=='drop':scene.update({'in':5.0,'take':4.0})
        if id=='convert':scene.update({'in':3.5,'take':4.0})
        if id=='send':scene.update({'in':3.0,'take':4.5})
        if id=='compress':scene['proofAt']=max(0,slots[id]-1.55)
        line={'hover':'03','drop':'04','compress':'05','convert':'06','send':'08'}.get(id)
        if line:placements[line]=cursor
        cursor+=slots[id]
    edit['recapStart']=cursor;edit['recapDuration']=3;cursor+=3
    edit['endStart']=cursor;placements['10']=cursor;placements['11']=cursor+edit['endFollow']
    voice_stem=np.zeros((40*SR,2),np.float32)
    for id,start in placements.items():
        lo=round(start*SR);voice_stem[lo:lo+len(lines[id])]+=lines[id]
        text=(voice/f'{id}.txt').read_text().strip().replace('Notchy.','Notchi.')
        edit['voice']['lines'].append({'id':id,'start':start,'end':start+dur[id],'text':text})
    edit['voice']['lines'].sort(key=lambda x:x['start'])
    save(ROOT/'renders/notchi-voice.wav',voice_stem)
    (ROOT/'edit.json').write_text(json.dumps(edit,indent=2)+'\n')
    from mix_audio import mix
    mix(edit, voice_stem)
    print('40-second voice-led plan:',json.dumps({s['id']:round(s['start'],3) for s in edit['scenes']}),flush=True)

if __name__=='__main__':main()
