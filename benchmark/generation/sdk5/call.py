#!/usr/bin/env python3
"""Measure generated Frankfurter clients against identical local PSR-7 responses."""
import json, random, subprocess, sys, time, urllib.error, urllib.request, urllib.parse
from pathlib import Path
from statistics import median

def fetch(**data):
    url='http://127.0.0.1:8809/call.php?'+urllib.parse.urlencode(data)
    try:
        with urllib.request.urlopen(url,timeout=10) as response:
            return response.read().decode()
    except urllib.error.HTTPError as error:
        raise RuntimeError(error.read().decode()) from None

def measure(worker,opcache,dataset):
    cmd=['php','-d',f'opcache.enable={opcache}','-d',f'opcache.enable_cli={opcache}',
        '-d','opcache.validate_timestamps=0','-d','opcache.file_update_protection=0','-d','opcache.jit=disable',
        '-d','display_errors=1','-d','error_reporting=-1','-S','127.0.0.1:8809']
    with open('worker.log','a') as log:
        proc=subprocess.Popen(cmd,stdout=log,stderr=log)
        try:
            for i in range(100):
                try:
                    if fetch(ready=1)=='ready':break
                except urllib.error.URLError:time.sleep(.02)
            else:raise RuntimeError('Worker unavailable')
            for v in variants:
                for a in range(2):
                    json.loads(fetch(version=v,alt=a,iterations=4,opcache=opcache))
            order=list(range(6))
            rng.shuffle(order)
            for block in order:
                for a in (block%2,1-block%2):
                    for i,v in enumerate(variants if (worker+block+a)%2==0 else variants[::-1]):
                        row=json.loads(fetch(version=v,alt=a,iterations=128,opcache=opcache))
                        dataset.append(dict(row,worker=worker,opcache=opcache,alt=a,block=block,version=v,position=i))
        finally:
            proc.terminate()
            proc.wait()

out=Path(sys.argv[1])
variants=sys.argv[2:] or ['v4','v5']
rng=random.Random(23122026)
samples=[]
for w in range(8):
    for o in (w%2,1-w%2):measure(w,o,samples)
with (out/'calls.jsonl').open('w') as stream:
    for row in samples:print(json.dumps(row),file=stream)
for v in variants:
    for o in (0,1):
        for a in (0,1):
            rows=[r for r in samples if r['version']==v and r['opcache']==o and r['alt']==a]
            print(v,o,a,*(round(median(r[p][m] for r in rows),2)
                for p in ['cold','warm'] for m in ['elapsed_us','peak_bytes']))
