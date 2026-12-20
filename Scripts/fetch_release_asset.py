#!/usr/bin/env python3
"""Verified, resumable ranged download of pinned public build artifacts.
Only complete parts are reused; the entire final SHA-256 must match upstream.
Never logs credentials or signed redirect URLs. Requires Python 3.9+ and curl.
"""
import argparse, concurrent.futures, hashlib, pathlib, shutil, subprocess
p=argparse.ArgumentParser();p.add_argument('url');p.add_argument('output',type=pathlib.Path)
p.add_argument('size',type=int);p.add_argument('sha256');a=p.parse_args()
def digest(path):
    value=hashlib.sha256()
    with path.open('rb') as stream:
        for data in iter(lambda:stream.read(1024*1024),b''):value.update(data)
    return value.hexdigest()
if a.output.is_file() and a.output.stat().st_size==a.size and digest(a.output)==a.sha256:raise SystemExit(0)
a.output.parent.mkdir(parents=True,exist_ok=True)
folder=a.output.parent/('.'+a.output.name+'.parts');folder.mkdir(exist_ok=True);chunk=512*1024
def part(start):
    end=min(a.size,start+chunk)-1;dest=folder/str(start);size=end-start+1
    if dest.is_file() and dest.stat().st_size==size:return start,dest
    staged=folder/(str(start)+'.partial')
    subprocess.run(['curl','--fail','--location','--silent','--show-error','--proto','=https',
                    '--retry','3','--connect-timeout','15','--max-time','120','--speed-time','30',
                    '--speed-limit','1024','--range',f'{start}-{end}',a.url+('&' if '?' in a.url else '?')+'notchiRange='+str(start),'-o',str(staged)],
                    check=True,stdout=subprocess.DEVNULL)
    if staged.stat().st_size!=size:raise RuntimeError('Artifact range size mismatch')
    staged.replace(dest);return start,dest
with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
    parts=sorted(pool.map(part,range(0,a.size,chunk)))
assembled=folder/'assembled'
with assembled.open('wb') as stream:
    for _,path in parts:
        with path.open('rb') as source:shutil.copyfileobj(source,stream)
if digest(assembled)!=a.sha256:
    raise RuntimeError('Artifact checksum mismatch; remove only this generated parts cache and retry')
assembled.replace(a.output);shutil.rmtree(folder)
print('Pinned release artifact verified.')
