#!/usr/bin/env python3
"""Validate exported base specs, decode, loudness, logo identity and provenance."""
import argparse,hashlib,json,subprocess
from pathlib import Path
from voice_plan import ROOT,FF,measure

parser=argparse.ArgumentParser()
parser.add_argument('--format',choices=['16x9','9x16'],default='16x9')
parser.add_argument('--captions',action='store_true')
args=parser.parse_args()
suffix='-captions' if args.captions else ''
size=(1080,1920) if args.format=='9x16' else (1920,1080)
movie=ROOT/f'renders/notchi-{args.format}{suffix}.mp4'
probe=json.loads(subprocess.check_output(['/opt/homebrew/bin/ffprobe','-v','error','-count_frames','-show_streams','-show_format','-of','json',str(movie)]))
v=next(s for s in probe['streams'] if s['codec_type']=='video')
a=next(s for s in probe['streams'] if s['codec_type']=='audio')
assert (v['width'],v['height'],v['r_frame_rate'],int(v['nb_read_frames']))==(*size,'60/1',2400)
assert abs(float(probe['format']['duration'])-40)<.03
assert a['sample_rate']=='48000' and a['channels']==2
subprocess.run([FF,'-v','error','-i',str(movie),'-f','null','-'],check=True)
loudness=measure(movie)
assert -14.5<=float(loudness['input_i'])<=-13.5,loudness
assert float(loudness['input_tp'])<=-1,loudness
original=ROOT.parent.parent/'Design/notchi-icon.svg'
assert original.read_bytes()==(ROOT/'assets/notchi-icon.svg').read_bytes()
edit=json.loads((ROOT/'edit.json').read_text())
assert edit['musicSourceStartSeconds']==95
assert len(edit['scenes'])==6
assert not any(s['id']=='shelf' for s in edit['scenes'])
margin=json.loads((ROOT/'review/voice-music-margin.json').read_text())
assert min(x['margin_LU'] for x in margin)>=12
report={
 'revision':json.loads((ROOT/'revision_plan.json').read_text())['revision'],'path':str(movie),'bytes':movie.stat().st_size,
 'duration_seconds':float(probe['format']['duration']),'width':v['width'],'height':v['height'],
 'fps':60,'frames':int(v['nb_read_frames']),'video':v['codec_name'],'audio':a['codec_name'],
 'integrated_LUFS':float(loudness['input_i']),'true_peak_dBTP':float(loudness['input_tp']),
 'minimum_voice_to_bed_LU':min(x['margin_LU'] for x in margin),
 'music_source_start_seconds':95,'music_source_end_seconds':135,
 'logo_unchanged':True,'source_clip_count':6,'full_decode':'passed',
 'sha256':hashlib.sha256(movie.read_bytes()).hexdigest(),
 'reference':'https://www.instagram.com/reel/DfEWcKnSGCa/',
 'reference_media_in_output':False,'published':False,
 'visual_review':'Transition-boundary stills reviewed; retained v3 framing and caption positions',
 'format':args.format,'captions':args.captions,
 'protected_media_unchanged':all(hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==expected for name,expected in json.loads((ROOT/'revisions/kinetic-v2/protected-media.json').read_text()).items())
}
(ROOT/f'review/delivery-v4-{args.format}{suffix}.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(report,indent=2))
