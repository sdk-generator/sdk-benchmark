#!/usr/bin/env python3
"""Measure CLI generation, then check every emitted type and route outside the timed interval."""
import argparse, hashlib, json, os, re, shutil, subprocess, sys
from pathlib import Path
from time import perf_counter

out=Path('/m/out')
parser=argparse.ArgumentParser()
parser.add_argument("label")
parser.add_argument("--version",choices=["v4","v5","both"],default="v5")
parser.add_argument("--repeat",type=int,default=1)
parser.add_argument("--only",nargs="+",default=[])
parser.add_argument("--save",nargs="+",default=[])
args=parser.parse_args()
assert re.fullmatch('[a-zA-Z0-9._-]+',args.label) and args.repeat>0
result=out/args.label
result.mkdir()
manifest=json.loads((out/'inventory.json').read_text())
selected=args.only or sorted(manifest,key=lambda k:len(manifest[k]['operations']))
assert set(selected)<=set(manifest)
php=['php','-d','memory_limit=2G','-d','opcache.enable_cli=0','-d','opcache.jit=disable']
versions=['v4','v5'] if args.version=='both' else [args.version]

def hash_files(directory):
    digest=hashlib.sha256()
    size=0
    for f in sorted(directory.rglob('*')):
        if f.is_file():
            b=f.read_bytes()
            digest.update(f.relative_to(directory).as_posix().encode()+b'\0'+b)
            size+=len(b)
    return digest.hexdigest(),size

def inventory(pkg,variant):
    ops=[]
    if variant=='v4':
        pattern=r"'method' => '([^']+)',\s+'path' => '([^']+)'"
        files=(pkg/'src/Resources').rglob('*.php')
    else:
        pattern=r"Methods::(\w+)\s*,\s*(?:uri:\s*)?'((?:[^'\\]|\\.)*)'"
        files=(pkg/'src/Api').rglob('*.php')
    for f in files:
        for verb,path in re.findall(pattern,f.read_text()):
            ops.append(verb+' '+path.replace("\\'","'").replace('\\\\','\\'))
    return sorted(ops)

def generate(name,variant,block,verify):
    record=manifest[name]
    spec=Path('/tmp/specs')/name/record['source']
    if spec.suffix=='.tar':spec=spec.parent/'api/api.raml'
    build=Path('/tmp/output')/f'{name}-{variant}-{block}'
    prefix=[*php,'bin/generate-sdk.php',*record['flags'],str(spec)]
    cmd=[*prefix,str(build),record['namespace'],record['package']]
    stats=Path('/tmp/timing')
    log=result/f'{name}-{variant}-{block}.log'
    with log.open('wb') as sink:
        t=perf_counter()
        status=subprocess.run(['/usr/bin/time','-f','%U %S %M','-o',str(stats),*cmd],
            cwd='/tmp/'+variant,stdout=sink,stderr=subprocess.STDOUT).returncode
        elapsed=perf_counter()-t
    user,system,rss=map(float,stats.read_text().splitlines()[-1].split())
    row=dict(sdk=name,version=variant,block=block,elapsed_s=round(elapsed,6),cpu_s=round(user+system,3),
        rss_kib=int(rss),expected=len(record['operations']),status=status)
    if status:return row
    row['tree'],row['bytes']=hash_files(build)
    row['src_bytes']=hash_files(build/'src')[1]
    row['files']=sum(1 for _ in build.rglob('*.php'))
    names=inventory(build,variant)
    if variant=='v5' and name=='commercetools-sdk':
        bindings=0
        for f in (build/'src/Api').rglob('*.php'):
            for fn in re.findall(r'public static function [\s\S]*?\n    \}',f.read_text()):
                fields=re.findall(r'string (\$scope\w+)',fn)
                if fields:
                    bindings+=1
                    assert 'requirements:' in fn and all(field in fn.split('requirements:',1)[1] for field in fields),f
        assert bindings==101,bindings
        row['session_scopes']=bindings
    row['found']=len(names)
    if names!=record['operations']:
        row['missing']=sorted(set(record['operations'])-set(names))
        row['extra']=sorted(set(names)-set(record['operations']))
    if len(set(names))!=len(names):
        row['duplicates']=len(names)-len(set(names))
    if verify:
        rt='/tmp/rt3' if variant=='v4' else '/tmp/rt4'
        with log.open('ab') as sink:
            row['load']=subprocess.run([*php,'/tmp/check.php',str(build),rt],stdout=sink,stderr=subprocess.STDOUT).returncode
        if name in args.save:
            subprocess.run(['tar','-cf',str(result/f'{name}-{variant}.tar'),'-C',str(build),'.'],check=True)
    shutil.rmtree(build)
    return row

def main():
    before=hash_files(Path('/tmp/v5/src'))[0]
    (result/'run.json').write_text(json.dumps(dict(arguments=vars(args),v5_src_sha256=before,
        v5_bin_sha256=hash_files(Path('/tmp/v5/bin'))[0],php=subprocess.check_output(['php','-v'],text=True),
        affinity=sorted(os.sched_getaffinity(0)),cpu=next(line for line in Path('/proc/cpuinfo').read_text().splitlines() if 'model name' in line)),indent=2))
    count=failures=0
    trees={}
    with (result/'generation.jsonl').open('w',buffering=1) as stream:
        for block in range(args.repeat):
            for idx,name in enumerate(selected):
                for v in (versions if (block+idx)%2==0 else versions[::-1]):
                    row=generate(name,v,block,block==0)
                    if block>0:
                        row['deterministic']=row.get('tree')==trees.get((name,v),'')
                    elif not row['status']:
                        trees[name,v]=row['tree']
                    print(json.dumps(row),file=stream)
                    ok=not row['status'] and not row.get('load') and not row.get('missing') and not row.get('duplicates') and row.get('deterministic',True)
                    failures+=not ok
                    if ok and block==0:count+=row['found']
                    print(v,name,block,row['elapsed_s'],row.get('found'),row.get('load'),'OK' if ok else 'FAIL',flush=True)
                    if not ok and (row['status'] or row.get('load')):
                        log=(result/f'{name}-{v}-{block}.log').read_text(errors='replace')
                        print(log[-540:],flush=True)
    print('Operations',count,'failures',failures)
    sys.exit(1 if failures else 0)

if __name__=='__main__':main()
