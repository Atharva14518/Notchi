#!/usr/bin/env python3
"""Final AAC gain and peak limiting; copy video without re-encoding."""
import json,subprocess,sys
from pathlib import Path
source=Path(sys.argv[1]);target=source.with_name(source.stem+'-audio-final.mp4')
pcm=Path(__file__).resolve().parent/'assets/soundtrack.wav'
ff='/opt/homebrew/bin/ffmpeg'
measure=subprocess.run([ff,'-hide_banner','-i',str(pcm),'-af','loudnorm=I=-14:TP=-1.4:LRA=7:print_format=json','-f','null','-'],stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,text=True,check=True)
s=json.JSONDecoder().raw_decode(measure.stderr[measure.stderr.rfind('{'):])[0]
# Encode from the clean PCM master, not a previously encoded AAC generation.
gain=-14-float(s['input_i'])
filt=f'volume={gain}dB,alimiter=limit=0.80:level=false:attack=1:release=50:latency=true'
subprocess.run([ff,'-v','error','-i',str(source),'-i',str(pcm),'-map','0:v:0','-map','1:a:0','-c:v','copy','-af',filt,'-ar','48000','-c:a','aac','-b:a','192k','-movflags','+faststart','-shortest','-y',str(target)],check=True)
target.replace(source)
