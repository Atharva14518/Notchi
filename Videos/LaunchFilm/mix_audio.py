#!/usr/bin/env python3
"""Remix existing narration without changing word or scene timing."""
import json, subprocess
import numpy as np
from voice_plan import ROOT, FF, SR, decode, save, measure

def mix(edit, voice_stem):
    voice=ROOT/'assets/voice'
    # Normalize the requested source gently, then duck it under every voice line.
    music_file=voice/'music-normalized.wav'
    subprocess.run([FF,'-v','error','-ss',str(edit['musicSourceStartSeconds']),'-t',str(edit['duration']),'-i',str(ROOT/'assets/music/source.webm'),'-af','loudnorm=I=-28:TP=-8:LRA=8','-ar',str(SR),'-ac','2','-y',str(music_file)],check=True)
    music=decode(music_file)[:40*SR];envelope=np.ones(len(music),np.float32)
    for entry in edit['voice']['lines']:
        lo=max(0,round((entry['start']-.08)*SR));hi=min(len(music),round((entry['end']+.12)*SR))
        envelope[lo:hi]=np.minimum(envelope[lo:hi],.36)
    # Smooth step edges without pumping; 90 ms ramps.
    window=np.ones(int(.09*SR),np.float32);window/=window.sum()
    envelope=np.convolve(envelope,window,mode='same')
    music*=envelope[:,None]
    music[:int(.5*SR)]*=np.linspace(0,1,int(.5*SR))[:,None]
    music[-int(1.1*SR):]*=np.linspace(1,0,int(1.1*SR))[:,None]
    effects=np.zeros_like(music)
    def tick(at,peak=.012,name='click_001.ogg'):
        data=decode(ROOT/'assets/sfx-source/Audio'/name);maximum=np.max(np.abs(data))
        if maximum:data*=peak/maximum
        lo=round(at*SR);hi=min(len(effects),lo+len(data));effects[lo:hi]+=data[:hi-lo]
    revision=json.loads((ROOT/'revision_plan.json').read_text())
    # Hits follow visible recorded clicks, never hover highlights or scrolls.
    for scene in edit['scenes']:
        for at in revision['clicks'].get(scene['id'],[]):tick(scene['start']+at,.009)
    # A soft, short low-passed CC0 hit on the spoken "nothing".
    hit=np.frombuffer(subprocess.check_output([FF,'-v','error','-i',str(ROOT/'assets/sfx-source/Audio/bong_001.ogg'),'-af','lowpass=f=650,afade=t=out:st=0.09:d=0.05','-t','0.14','-ac','2','-ar',str(SR),'-f','f32le','-']),np.float32).reshape(-1,2).copy()
    hit*=.012/max(np.max(np.abs(hit)),1e-9)
    lo=round(revision['nothingHit']*SR);effects[lo:lo+len(hit)]+=hit
    for i in range(8):tick(revision['countdownStart']+i*(revision['countdownEnd']-revision['countdownStart'])/8,.0025)
    for i in range(6):tick(edit['recapStart']+.06+i*.22,.007)
    tick(edit['endStart']+.15,.009,'select_008.ogg')
    stems=voice/'stems';stems.mkdir(exist_ok=True)
    save(stems/'music.wav',music);save(stems/'effects.wav',effects)
    premix=stems/'premix.wav';save(premix,voice_stem+music+effects)
    stats=measure(premix)
    filt=f"loudnorm=I=-14:TP=-1.2:LRA=7:measured_I={stats['input_i']}:measured_TP={stats['input_tp']}:measured_LRA={stats['input_lra']}:measured_thresh={stats['input_thresh']}:offset={stats['target_offset']}:linear=true:print_format=json"
    run=subprocess.run([FF,'-hide_banner','-i',str(premix),'-af',filt,'-ar',str(SR),'-ac','2','-y',str(ROOT/'assets/soundtrack.wav')],stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,text=True,check=True)
    (ROOT/'review/audio-master.json').write_text(json.dumps({'premix':stats,'master':json.JSONDecoder().raw_decode(run.stderr[run.stderr.rfind('{'):])[0]},indent=2)+'\n')

if __name__ == '__main__':
    edit=json.loads((ROOT/'edit.json').read_text())
    mix(edit, decode(ROOT/'renders/notchi-voice.wav'))
    print(f"Music source begins at {edit['musicSourceStartSeconds']} seconds; narration unchanged.")
