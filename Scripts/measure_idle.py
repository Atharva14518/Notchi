#!/usr/bin/env python3
"""30-second one-core CPU average + sampled RSS. No filenames or environment."""
import json, pathlib, subprocess, sys, time
pid=int(sys.argv[1]); output=pathlib.Path(sys.argv[2])
def sample():
    result=subprocess.check_output(['ps','-p',str(pid),'-o','time=,rss='],text=True).strip().split()
    clock,rss=result
    days=0
    if '-' in clock: d,clock=clock.split('-');days=int(d)
    parts=list(map(float,clock.split(':')))
    seconds=parts[-1]+parts[-2]*60+(parts[-3]*3600 if len(parts)==3 else 0)+days*86400
    return seconds,int(rss)/1024
start,rss=sample(); begin=time.monotonic(); peaks=[rss]
for _ in range(30):
    time.sleep(1);end,rss=sample();peaks.append(rss)
elapsed=time.monotonic()-begin
cpu=100*(end-start)/elapsed
result=dict(durationSeconds=round(elapsed,2),cpuPercentOneCore=round(cpu,3),
            rssMiB=round(peaks[-1],2),peakRssMiB=round(max(peaks),2),
            cpuTargetPassed=cpu<1,rssBelow80MiB=peaks[-1]<80,
            physicalFootprint='See footprint.json / Instruments; RSS is a different metric')
output.write_text(json.dumps(result,indent=2)+'\n')
