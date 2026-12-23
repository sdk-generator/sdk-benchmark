#!/usr/bin/env python3
"""Check run evidence before building a self-contained summary."""
import csv, json, statistics, sys
from pathlib import Path
from statistics import median

base=Path(sys.argv[1])
v4=base/sys.argv[2]
v5=base/sys.argv[3]
paired=base/sys.argv[4]
def read(path):
    return [json.loads(line) for line in path.read_text().splitlines()]

def by_sdk(path):
    data={}
    for row in read(path/'generation.jsonl'):
        assert not row['status'] and not row.get('load') and not row.get('missing') and not row.get('duplicates'),row['sdk']
        assert row.get('deterministic',True)
        versions=data.setdefault((row['sdk'],row['version']),[])
        if versions:assert versions[0]['tree']==row['tree']
        versions.append(row)
    return data

ref=by_sdk(v4)
cur=by_sdk(v5)
pairs=by_sdk(paired)
assert len(ref)==len(cur)==25
assert all(r[0]['load']==0 for tree in (ref,cur,pairs) for r in tree.values())
assert (v5/'integrations.log').read_text().count(" OK:")==5
assert sum(r[0]['found'] for r in ref.values())==3984
assert sum(r[0]['found'] for r in cur.values())==3989
assert all(len(r)>=2 for r in cur.values())
assert all(len(r)==6 for r in pairs.values())
assert len(pairs)==6
assert len(cur["commercetools-sdk","v5"][0]["extra"])==5
assert cur["commercetools-sdk","v5"][0]["session_scopes"] == 101
for (name,v),rows in pairs.items():
    expected=(ref if v=='v4' else cur)[name,v][0]
    assert expected['tree']==rows[0]['tree'],(name,v,expected['tree'],rows[0]['tree'])
manifest=base/'inventory.json'
if not manifest.is_file():manifest=base/'inputs.json'
inventory=json.loads(manifest.read_text())
calls=read(paired/'calls.jsonl')
assert len(calls)==384
def summary(rows,key):
    return median(r[key] for r in rows)

defs={'elapsed_s':'seconds','cpu_s':'CPU seconds','rss_kib':'RSS KiB','bytes':'package bytes','src_bytes':'src bytes','files':'PHP files','found':'operations'}
gen=[]
for name in sorted(inventory):
    a=ref[name,'v4']
    b=cur[name,'v5']
    values=dict(sdk=name,source=inventory[name]['source'],input_sha256=inventory[name]['inputs_sha256'])
    for key in defs:
        for col,data in [('v4',a),('v5',b)]:values[f'{key}_{col}']=summary(data,key)
    gen.append(values)
def export(name,rows):
    with (base/name).open('w',newline='',encoding='utf-8-sig') as file:
        w=csv.DictWriter(file,list(rows[0]))
        w.writeheader()
        w.writerows(rows)

def aggregate(label,items,measure,unit):
    old,new=items['v4'],items['v5']
    assert len(old)==len(new)
    paired_pct=median([(b/a-1)*100 for a,b in zip(old,new)])
    def ppr(prefix,values):
        lower,_,upper=statistics.quantiles(values,n=4,method='inclusive')
        return {f'{prefix}_median':round(median(values),4),f'{prefix}_q1':round(lower,4),f'{prefix}_q3':round(upper,4)}
    return dict(case=label,measure=measure,unit=unit,n=len(old),**ppr('v4',old),**ppr('v5',new),paired_pct=round(paired_pct,3),v5_lower=sum(a>b for a,b in zip(old,new)))

measured=[]
for name in sorted({k[0] for k in pairs}):
    for k,u in defs.items():
        measured.append(aggregate(name,{v:[x[k] for x in pairs[name,v]] for v in ['v4','v5']},k,u))
callrows=[]
for o in [1,0]:
    for alt in [0,1]:
        subset=[r for r in calls if r['opcache']==o and r['alt']==alt]
        for phase in ('cold','warm'):
            for metric,unit in [('elapsed_us','µs'),('cpu_us','µs'),('peak_bytes','bytes')]:
                values={}
                for v in ['v4','v5']:
                    s=sorted([r for r in subset if r['version']==v],key=lambda r:(r['worker'],r['block']))
                    assert len(s)==48 and sum(r['position'] for r in s)==24
                    values[v]=[r[phase][metric] for r in s]
                callrows.append(aggregate(f'{o}.{alt}.{phase}',values,metric,unit))

export('generation.csv',gen)
export('paired.csv',measured)
export('calls.csv',callrows)
summary_out=dict(routes=3989,additional=cur['commercetools-sdk','v5'][0]['extra'],totals={})
for col in ['v4','v5']:
    summary_out['totals'][col]={k:(max if k=='rss_kib' else sum)(row[f'{k}_{col}'] for row in gen) for k in defs}
(base/'summary.json').write_text(json.dumps(summary_out,indent=2)+'\n')
print(json.dumps(summary_out['totals']))
for name in ['rss_kib','bytes','files']:
    print('increase in',name,[(g['sdk'],round(g[name+'_v5']/g[name+'_v4'],2)) for g in gen if g[name+'_v5']>g[name+'_v4']])
for r in measured+callrows:
    if r['measure'] in ('elapsed_s','elapsed_us'):print(r['case'],r['v4_median'],r['v5_median'],r['paired_pct'])
