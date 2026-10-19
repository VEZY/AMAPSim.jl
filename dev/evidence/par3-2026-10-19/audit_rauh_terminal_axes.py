#!/usr/bin/env python3
"""Report raw terminal-axis geometry and repeated OPF topology identifiers.

This reads retained artifacts only. It neither simulates nor modifies them.
Repeated IDs are an observation, not a source-to-binary identity assertion.
"""
from __future__ import annotations
import argparse
import collections
import hashlib
import json
from pathlib import Path
import re
import tomllib
import xml.etree.ElementTree as ET

VERSION=1
CODE=re.compile(r'[\^/+<]*([A-Za-z$]+)([0-9]+)')

def record(path):
    return {'filename':path.name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'size_bytes':path.stat().st_size}

def mtg_axes(path):
    lines=path.read_text(encoding='latin1').splitlines();headers=[i for i,l in enumerate(lines) if l.startswith('ENTITY-CODE')]
    if len(headers)!=1:raise ValueError('MTG must have one ENTITY-CODE header')
    h=lines[headers[0]].split('\t');first=h.index('XX');columns={k:h.index(k) for k in ('XX','YY','ZZ','Dia','STEP','DEATH')};axes={};current={};children=collections.Counter();counts=collections.Counter()
    for line in lines[headers[0]+1:]:
        if not line.strip() or line.lstrip().startswith('#'):continue
        fields=line.split('\t');codes=[(i,c.strip()) for i,c in enumerate(fields[:first]) if c.strip()]
        if len(codes)!=1:raise ValueError('expected one entity code per MTG body row')
        order,code=codes[0];match=CODE.fullmatch(code)
        if match is None:raise ValueError('invalid MTG entity code')
        symbol=match[1];counts[symbol]+=1
        def value(name):return fields[columns[name]].strip() if len(fields)>columns[name] else ''
        if symbol=='B':
            if order==0:axis_path=()
            else:
                parent=current[order-1];bearer=len(axes[parent]['internodes']);key=(parent,bearer);children[key]+=1;axis_path=parent+(bearer,children[key])
            if axis_path in axes:raise ValueError('duplicate botanical axis path')
            axes[axis_path]={'order':order,'internodes':[],'U':0,'Z':0,'steps':[],'DEATH':value('DEATH')};current[order]=axis_path
            for deeper in tuple(current):
                if deeper>order:del current[deeper]
        elif symbol in ('U','Z'):
            a=axes[current[order]];a[symbol]+=1
            if symbol=='U':a['steps'].append(value('STEP'))
        elif symbol=='E':
            a=axes[current[order]];a['internodes'].append({k:float(value(k)) for k in ('XX','YY','ZZ','Dia')})
    return axes,dict(counts)

def main():
    p=argparse.ArgumentParser();p.add_argument('mtg',type=Path);p.add_argument('opf',type=Path);p.add_argument('julia_manifest',type=Path);p.add_argument('julia_direct',type=Path);p.add_argument('output',type=Path);a=p.parse_args()
    if a.output.exists():raise ValueError('refusing to overwrite report')
    axes,symbols=mtg_axes(a.mtg);terminal={k:v for k,v in axes.items() if k and len(v['internodes'])==1 and v['U']==1 and v['steps']==['78']}
    tip_equal=0;dia_zero=0;positive_dia=0;both=0;by_order=collections.Counter();deaths=collections.Counter()
    for key,axis in terminal.items():
        bearer=axes[key[:-2]]['internodes'][key[-2]-1];child=axis['internodes'][0]
        equal=all(child[k]==bearer[k] for k in ('XX','YY','ZZ'));zero=child['Dia']==0
        tip_equal+=equal;dia_zero+=zero;both+=equal and zero;positive_dia+=child['Dia']>0;by_order[axis['order']]+=1;deaths[axis['DEATH']]+=1
    root=ET.parse(a.opf).getroot();local=lambda e:e.tag.split('}')[-1].lower();classes=collections.defaultdict(list)
    for b in root.iter():
        if local(b)!='branch' or b.attrib.get('scale')!='2':continue
        ids=[(x.text or '').strip() for x in b if local(x)=='topoid']
        if len(ids)!=1 or not ids[0]:raise ValueError('scale2 branch must expose exactly one nonempty own topoId')
        classes[b.attrib.get('class','').strip()].append(ids[0])
    groups={}
    for name,ids in sorted(classes.items()):
        multiplicities=collections.Counter(ids);groups[name]={'branch_count':len(ids),'distinct_topoId_count':len(multiplicities),'topoId_multiplicities':dict(sorted(multiplicities.items()))}
    manifest=tomllib.loads(a.julia_manifest.read_text());plant=manifest['plants'][0];summary=plant['summary'];age_rows=plant['legacy_mtg_physiological_ages'];age78=sum(r['axis_count'] for r in age_rows if r['physiological_age']==78);direct=tomllib.loads(a.julia_direct.read_text());sites=direct['total_development_sites'];realized=summary['developed_internode_count']
    report={'schema_version':1,'analysis_version':VERSION,'analysis_script':record(Path(__file__)),'inputs':{'raw_mtg':record(a.mtg),'raw_opf':record(a.opf),'julia_manifest':record(a.julia_manifest),'julia_direct':record(a.julia_direct)},'raw_columns':['ENTITY-CODE','STEP','DEATH','XX','YY','ZZ','Dia'],'raw_mtg_symbol_counts':symbols,'terminal_subset':{'definition':'Nonprimary raw MTG axis with exactly one E, one U, and sole U.STEP equal to literal78; no inferred OPF physiological age.','axis_count':len(terminal),'counts_by_global_branching_order':dict(sorted(by_order.items())),'raw_DEATH_counts':dict(sorted(deaths.items())),'child_E_tip_equal_to_preceding_bearer_E_tip':tip_equal,'child_E_Dia_equal_to_zero':dia_zero,'both_tip_equal_and_Dia_zero':both,'child_E_Dia_positive':positive_dia,'numeric_scope':'Exact equality of parsed printed MTG coordinates; no tolerance or geometry acceptance claim.'},'opf_scale2_branches_by_raw_class':groups,'julia_observations':{'legacy_visible_axis_count':summary['legacy_mtg_axis_count'],'legacy_visible_element_count':summary['legacy_mtg_element_count'],'visible_axes_with_InitialPhysiologicalAge78':age78,'total_development_sites':sites,'developed_realized_internodes':realized,'development_sites_minus_realized_internodes':sites-realized},'arithmetic_context':{'raw_terminal_axis_count_minus_Julia_visible_initial_age78':len(terminal)-age78,'raw_inflo_count_matches_raw_terminal_subset_size':groups.get('inflo',{}).get('branch_count')==len(terminal)},'limits':['This is a read-only artifact audit, not a new simulation.','OPF classinflo and MTG STEP78 groups have matching counts; this alone does not establish individual cross-file homology.','Repeated raw topoId values are directly observed. Their shared-topology interpretation relies on separately reviewed source; archived source revision remains unknown.','Julia InitialPhysiologicalAge and raw MTG U.STEP are reported separately rather than asserted identical.','No topology simplification setting is inferred as confirmed from the archived invocation, which omitted explicit -S/-s.','No empty stub is inferred from absent OPF phyAge. No RNG identity, distributions, biological validation or geometry parity is claimed.']}
    a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text(json.dumps(report,sort_keys=True,indent=2)+'\n');print(json.dumps({'report':str(a.output),'sha256':record(a.output)['sha256'],'terminal_axes':len(terminal),'equal_tips':tip_equal,'zero_Dia':dia_zero,'inflo_topoIds':groups.get('inflo',{}).get('distinct_topoId_count')},sort_keys=True))
if __name__=='__main__':main()
