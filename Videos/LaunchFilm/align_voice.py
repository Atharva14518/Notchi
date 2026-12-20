#!/usr/bin/env python3
"""Word timestamps from each clean line avoid spreading words across silences."""
import json,re,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parent;WORK=ROOT.parents[1]
WHISPER=WORK/'build/video-tools/whisper/compiled/bin/whisper-cli'
MODEL=WORK/'build/hyperframes-cache/whisper/models/ggml-base.en.bin'
edit=json.loads((ROOT/'edit.json').read_text());words=[];per_line={}
out=ROOT/'review/alignment';out.mkdir(exist_ok=True)
for line in edit['voice']['lines']:
    id=line['id'];wav=out/f'{id}.wav';prefix=out/id
    subprocess.run(['/opt/homebrew/bin/ffmpeg','-v','error','-i',str(ROOT/f'assets/voice/normalized/{id}.wav'),'-ar','16000','-ac','1','-c:a','pcm_s16le','-y',str(wav)],check=True)
    with (out/f'{id}.log').open('w') as log:
        subprocess.run([str(WHISPER),'-m',str(MODEL),'-f',str(wav),'-l','en','-ml','1','-sow','-ojf','--dtw','base.en','-of',str(prefix)],stdout=log,stderr=log,check=True)
    segments=json.loads(prefix.with_suffix('.json').read_text())['transcription'];current=[]
    for segment in segments:
        text=segment['text'].strip()
        if not text or text.startswith('[_'):continue
        if id=='10' and not current:text='Notchi.'
        if id=='06' and text.lower().strip('.,')=='tab':text='tap.'
        start=max(0,segment['offsets']['from']/1000);end=min(line['end']-line['start'],segment['offsets']['to']/1000)
        if end<=start:continue
        current.append({'text':text,'start':round(line['start']+start,4),'end':round(line['start']+end,4),'line':id})
    per_line[id]=current;words+=current
def first(id):return per_line[id][0]['start']
edit['introUntil']=first('02');edit['introDuration']=first('03')
for s in edit['scenes']:
    id={'hover':'03','drop':'04','compress':'05','convert':'06','send':'08'}.get(s['id'])
    if id:s['start']=first(id)
for i,s in enumerate(edit['scenes']):
    end=edit['scenes'][i+1]['start'] if i+1<len(edit['scenes']) else edit['recapStart']
    s['duration']=end-s['start']
edit['endStart']=first('10');edit['endDuration']=40-edit['endStart'];edit['recapDuration']=edit['endStart']-edit['recapStart']
edit['endFollow']=first('11')-edit['endStart']
edit['endDrop']=next(w['start'] for w in per_line['10'] if 'drop' in w['text'].lower())-edit['endStart']
for s in edit['scenes']:
    if s['id']=='hover':
        opening=next(w['start'] for w in per_line['03'] if 'opens' in w['text'].lower())-s['start']
        s['startHold']=max(.3,opening-.4);s['take']=s['duration']-s['startHold']
    if s['id']=='compress':
        s['numberAt']=next(w['start'] for w in per_line['05'] if '2.1' in w['text'])-s['start']
        s['beforeAt']=next(w['start'] for w in per_line['05'] if '105' in w['text'])-s['start']
        s['proofAt']=s['numberAt']
words.sort(key=lambda w:w['start'])
(ROOT/'voice-timing.json').write_text(json.dumps(words,indent=2)+'\n')
(ROOT/'edit.json').write_text(json.dumps(edit,indent=2)+'\n')
def timestamp(s):
    n=round(s*1000);return f'{n//3600000:02}:{n//60000%60:02}:{n//1000%60:02},{n%1000:03}'
cues=[]
for line in edit['voice']['lines']:
    w=per_line[line['id']]
    for i in range(0,len(w),5):
        group=w[i:i+5]
        cues.append(f"{len(cues)+1}\n{timestamp(group[0]['start'])} --> {timestamp(group[-1]['end'])}\n{' '.join(x['text'] for x in group)}\n")
(ROOT/'renders/notchi.srt').write_text('\n'.join(cues))
print('Aligned',len(words),'words; corrected brand spelling and tap in captions. No scan/shelf narration.')
