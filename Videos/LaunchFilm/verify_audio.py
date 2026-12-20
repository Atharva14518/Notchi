#!/usr/bin/env python3
"""Check each narration line against the combined music/effects stem."""
import json, subprocess
from voice_plan import ROOT, FF, decode, save

def level(path,start,end):
    r=subprocess.run([FF,'-hide_banner','-ss',str(start),'-t',str(end-start),'-i',str(path),'-af','loudnorm=I=-14:TP=-1:LRA=7:print_format=json','-f','null','-'],stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,text=True,check=True)
    return float(json.JSONDecoder().raw_decode(r.stderr[r.stderr.rfind('{'):])[0]['input_i'])

edit=json.loads((ROOT/'edit.json').read_text())
stems=ROOT/'assets/voice/stems'
save(stems/'bed.wav',decode(stems/'music.wav')+decode(stems/'effects.wav'))
results=[]
for line in edit['voice']['lines']:
    a,b=line['start'],line['end']
    voice=level(ROOT/'renders/notchi-voice.wav',a,b)
    bed=level(stems/'bed.wav',a,b)
    results.append({'line':line['id'],'voice_LUFS':voice,'music_effects_LUFS':bed,'margin_LU':round(voice-bed,2)})
(ROOT/'review/voice-music-margin.json').write_text(json.dumps(results,indent=2)+'\n')
minimum=min(x['margin_LU'] for x in results)
print(f'Minimum narration-to-bed margin: {minimum:.2f} LU')
if minimum<12:raise SystemExit('Music/effects need further ducking')
