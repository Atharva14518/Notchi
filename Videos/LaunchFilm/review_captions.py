#!/usr/bin/env python3
"""Sample every caption phrase from the final MP4, including the active word."""
import sys,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parent
fmt=sys.argv[1];out=ROOT/f'review/v3-{fmt}-caption-frames';out.mkdir(exist_ok=True)
# One sample inside every short caption phrase.
times=[.65,1.65,2.8,4.75,6.3,7.5,10.1,12.5,14.5,15.95,17.1,19,20,26,27.4,28.6,33,34.5,36.1,37]
for n,t in enumerate(times):
 subprocess.run(['/opt/homebrew/bin/ffmpeg','-v','error','-ss',str(t),'-i',str(ROOT/f'renders/notchi-{fmt}-captions.mp4'),'-frames:v','1','-y',str(out/f'frame-{n:02}-at-{t}s.png')],check=True)
subprocess.run([sys.executable,str(ROOT/'review_frames.py'),str(out)],check=True)
