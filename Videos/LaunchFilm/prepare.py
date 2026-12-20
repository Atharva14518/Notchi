#!/usr/bin/env python3
"""Prepare copies, never modify originals. All export media is local."""
import argparse, json, subprocess, shutil
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent
FF = shutil.which('ffmpeg') or '/opt/homebrew/bin/ffmpeg'
EDIT = json.loads((ROOT/'edit.json').read_text())

def run(args):
    subprocess.run([FF, '-hide_banner', '-loglevel', 'error', *args], check=True)

def pcm(path, duration=None):
    args=[FF,'-v','error','-i',str(path)]
    if duration: args += ['-t', str(duration)]
    args += ['-vn','-ac','2','-ar','48000','-f','f32le','-']
    return np.frombuffer(subprocess.check_output(args),np.float32).reshape(-1,2).copy()

def main():
    parser=argparse.ArgumentParser();parser.add_argument('--video-only',action='store_true');args=parser.parse_args()
    assets=ROOT/'assets'; prepared=assets/'prepared'; prepared.mkdir(exist_ok=True)
    (assets/'fonts').mkdir(exist_ok=True)
    for weight in ['Regular','Medium','SemiBold','Black']:
        shutil.copyfile(ROOT.parents[1]/f'Resources/Fonts/Poppins/Poppins-{weight}.ttf',assets/'fonts'/f'Poppins-{weight}.ttf')
    shutil.copyfile(ROOT.parents[1]/'Design/notchi-icon.svg',assets/'notchi-icon.svg')
    shutil.copyfile(ROOT/'node_modules/gsap/dist/gsap.min.js',assets/'gsap.min.js')
    for s in EDIT['scenes']:
        target=prepared/(s['id']+'.mp4')
        source=assets/'clips'/(s['source']+'.mov')
        # Cropping removes the surrounding editor/desktop. Rounded framing is
        # applied by the composition, without stretching the source recording.
        height=s.get('cropHeight',810);hold=s.get('startHold',0)
        vf=f"crop=800:{height}:130:0,setpts=(PTS-STARTPTS)*{(s['duration']-hold)/s['take']},fps=60,setsar=1"
        if hold:vf+=f',tpad=start_duration={hold}:start_mode=clone'
        if s['id']=='send':
            # The non-demo document's name is visible from ~2.5 s onward.
            # Redact pixels, never replace the name with invented product UI.
            vf="crop=800:810:130:0,split[clean][private];[private]crop=206:38:248:230,boxblur=12:2:6:2[redacted];[clean][redacted]overlay=248:230,setpts=(PTS-STARTPTS)*"+str(s['duration']/s['take'])+",fps=60,setsar=1"
        if s['id']=='compress' and 'numberAt' in s:
            cut=7.05-s['in'];before=s['numberAt'];after=s['duration']-before
            vf=(f'crop=800:810:130:0,split[before][after];'
                f'[before]trim=start=0:end={cut},setpts=(PTS-STARTPTS)*{before/cut}[part1];'
                f'[after]trim=start={cut}:end={s["take"]},setpts=(PTS-STARTPTS)*{after/(s["take"]-cut)}[part2];'
                '[part1][part2]concat=n=2:v=1:a=0,fps=60,setsar=1')
        if s['id']=='convert':vf+=",drawbox=x=28:y=530:w=370:h=55:color=0x0B0B0F:t=fill:enable='gte(t,2.56)'"
        filters=['-vf',vf]
        # Split/overlay graphs need a complex graph with an explicit output.
        if s['id']=='send' or (s['id']=='compress' and 'numberAt' in s): filters=['-filter_complex',vf+'[v]','-map','[v]']
        run(['-ss',str(s['in']),'-t',str(s['take']),'-i',str(source),*filters,
             '-an','-t',str(s['duration']),'-c:v','libx264','-preset','fast','-crf','16',
             '-pix_fmt','yuv420p','-movflags','+faststart','-y',str(target)])
        print('Prepared',s['id'],flush=True)

    if not args.video_only:
        from mix_audio import mix
        mix(EDIT, pcm(ROOT/'renders/notchi-voice.wav'))

if __name__=='__main__': main()
