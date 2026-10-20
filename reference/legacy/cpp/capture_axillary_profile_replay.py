#!/usr/bin/env python3
"""New opt-in delayed-type1 axillary Bernoulli observer, reusing pinned source build tooling."""
from __future__ import annotations
import argparse,json,math,shutil,struct,subprocess,sys
from pathlib import Path
import capture_negative_endpoint_replay as core
import capture_lateral_birth_replay as capacity
from capture_replay import replace_lines

HERE=Path(__file__).resolve().parent
VERSION=1
ORACLE='native_cpp_axillary_profile_source'
COLUMNS=core.COLUMNS+('lateral_production_index','whorl_slot','whorl_size')
INTS=core.INTEGER_COLUMNS|{'lateral_production_index','whorl_slot','whorl_size'}
P=struct.unpack('f',struct.pack('f',.4))[0]
_original_patches=core.replay_patches


def tape_rows(path:Path)->list[dict]:
    raw=path.read_bytes()
    if len(raw)>65535 or b'\0'in raw:raise ValueError('short ASCII tape required')
    result=[]
    for line in raw.decode('ascii').splitlines():
        if not line.strip()or line.lstrip().startswith('#'):continue
        fields=line.split()
        if len(fields)!=16:raise ValueError('sixteen columns required')
        row={k:int(v)if k in INTS else float(v)for k,v in zip(COLUMNS,fields)}
        if any(not math.isfinite(v)for v in row.values())or not 0<=row['value']<1:raise ValueError('invalid tape value')
        if row['role_code']in (4,5):
            expected=dict(law_code=3,n=-1,p=1,d=0,trial_index=1,lateral_production_index=0,whorl_slot=0,whorl_size=0)
        elif row['role_code']==6:
            expected=dict(law_code=2,n=1,p=P,d=0,trial_index=1)
            if not 1<=row['whorl_slot']<=row['whorl_size']or row['lateral_production_index']<1:raise ValueError('invalid actual slot')
        else:raise ValueError('unsupported role')
        if any(row[k]!=v for k,v in expected.items()):raise ValueError('unsupported law/slot scope')
        result.append(row)
    if len(result)>256:raise ValueError('uniform capacity exceeded')
    return result


def patches(copied:Path)->list[dict]:
    edits=_original_patches(copied)
    name='VitisModels/AmapSimMod/RamifEngineAMAP.cpp';path=copied/name;raw=path.read_bytes();text=raw.decode('latin1')
    anchor='if (!bernouilli (theBranc->getPlant(),pb))'
    replacement='''oracle_axillary_context(theBranc,Scheduler::instance()->getTopClock(),theBud->birthTime,theBud->getGrowth()->phyAgeRef,phyAgeLoc,theBranc->getCurrentGuIndex(),int(theBranc->getCurrentCycleIndexWithinGu()),theBranc->getTestIndexWithinGu(),lpIndex+1,i+1,nbre,type);
        const long oracle_axillary_result=bernouilli(theBranc->getPlant(),pb);
        oracle_axillary_clear();
        if (!oracle_axillary_result)'''
    changed=core.legacy.replace_once(text,anchor,replacement).encode('latin1');path.write_bytes(changed)
    edits.append(dict(path=name,kind='actual_verticille_slot_context',before_sha256=core.legacy.digest(raw),replay_sha256=core.legacy.digest(changed)))
    name='VitisCore/randomFct.cpp';path=copied/name;raw=path.read_bytes();text=raw.decode('latin1')
    text=core.legacy.replace_once(text,'oracle_endpoint_unsupported("bernoulli",1,p,0);','if (!oracle_axillary_begin(p)) oracle_endpoint_unsupported("bernoulli",1,p,0);')
    text=replace_lines(text,'if (t>=p)\n\t\treturn(0);\n\telse\n\t\treturn(1);','if (t>=p)\n        { oracle_axillary_end(t,0); return(0); }\n\telse\n        { oracle_axillary_end(t,1); return(1); }')
    changed=text.encode('latin1');path.write_bytes(changed)
    edits.append(dict(path=name,kind='observe_native_bernoulli_comparison',before_sha256=core.legacy.digest(raw),replay_sha256=core.legacy.digest(changed)))
    return edits


def validate_rows(rows:list[dict],values:list[float],expected:list[dict]|None=None)->list[dict]:
    if not rows or any(r.get('schema_version')!=1 for r in rows):raise ValueError('raw schema differs')
    if any(any(isinstance(v,float)and not math.isfinite(v)for v in r.values())for r in rows):raise ValueError('nonfinite source observation')
    terminals=[r for r in rows if r['record_kind']=='endpoint_terminal']
    if len(terminals)!=1:raise ValueError('one terminal required')
    terminal=terminals[0];active=None;actual=[]
    binding=['event_index','axis_id','time','gu_index_zero_based','cycle_index_zero_based','test_cursor_zero_based','role_code','lateral_production_index','whorl_slot','whorl_size','mechanism_source_code','bearer_reference_age','query_reference_age','current_reference_age','birth_time','law_code','n','p','d']
    families={'negative_binomial_begin':('residence_draw','residence_end'),'axillary_begin':('axillary_draw','axillary_end')}
    def scope(row):
        if row['role_code']in (4,5):
            required=dict(law_code=3,n=-1,p=1,d=0,lateral_production_index=0,whorl_slot=0,whorl_size=0,mechanism_source_code=0,bearer_reference_age=-1)
        elif row['role_code']==6:
            required=dict(law_code=2,n=1,p=P,d=0,lateral_production_index=1,mechanism_source_code=2)
            if type(row['whorl_slot'])is not int or type(row['whorl_size'])is not int or not 1<=row['whorl_slot']<=row['whorl_size']:raise ValueError('invalid actual slot')
        else:raise ValueError('unsupported role')
        if any(row[k]!=v for k,v in required.items())or row.get('trial_index',1)!=1:raise ValueError('law arguments/context outside scope')
    for row in rows:
        kind=row['record_kind']
        if kind in families:
            if active is not None:raise ValueError('nested law')
            scope(row);active=dict(begin=row,family=families[kind])
        elif kind in ('residence_draw','axillary_draw'):
            if active is None or 'draw'in active or kind!=active['family'][0]:raise ValueError('unbound/mixed family draw')
            scope(row)
            if any(row[k]!=active['begin'][k]for k in binding):raise ValueError('begin/draw context differs')
            projected={k:row[k]for k in COLUMNS};i=len(actual)
            if i>=len(values)or row['draw_index']!=i+1 or row['call_index']!=i+1 or row['value']!=values[i]or row.get('trial_index')!=1:raise ValueError('draw order/value differs')
            active['draw']=row;actual.append(projected)
        elif kind in ('residence_end','axillary_end'):
            if active is None or 'draw'not in active or kind!=active['family'][1]:raise ValueError('unbound/mixed family law result')
            scope(row);draw=active['draw'];begin=active['begin']
            if any(row[k]!=draw[k]or row[k]!=begin[k]for k in binding):raise ValueError('law context/result binding differs')
            used=struct.unpack('f',struct.pack('f',draw['value']))[0]
            if row['uniform_float']!=used or row['uniform_count']!=1:raise ValueError('native uniform differs')
            wanted=int(used<draw['p'])if kind=='axillary_end'else 0
            if row['result']!=wanted:raise ValueError('native law result differs')
            if kind=='axillary_end'and row.get('call_index')!=draw['call_index']:raise ValueError('result call order differs')
            active=None
    if terminal['uniform_count']!=len(actual):raise ValueError('terminal count differs')
    if active is not None and not(terminal['stop_kind']=='uniform_budget'and'draw'not in active):raise ValueError('unfinished law')
    if expected is not None and actual!=expected:raise ValueError('strict replay differs')
    if terminal['stop_kind']=='stage_complete':core.legacy.validate_capture_rows(rows,1,False)
    elif terminal['stop_kind']not in ('unsupported_random','event_budget','uniform_budget')or rows[-1]is not terminal:raise ValueError('unsupported terminal')
    return actual


def validate_for_legacy_capture(rows,values,expected=None):
    actual=validate_rows(rows,values,expected)
    # Compatibility with the immutable capture driver's exit-status dispatch.
    # Only its in-memory classification changes; raw bytes retain uniform_budget,
    # and capture() restores that exact source terminal before publication.
    terminal=next(r for r in rows if r['record_kind']=='endpoint_terminal')
    if terminal['stop_kind']=='uniform_budget':terminal['stop_kind']='event_budget'
    return actual


def provenance()->dict:
    if core.legacy.digest((HERE/'capture_negative_endpoint_replay.py').read_bytes())!=capacity.BASE_SHA256:raise ValueError('immutable producer changed')
    return dict(oracle=ORACLE,base_producer_sha256=capacity.BASE_SHA256,header_sha256=core.legacy.digest((HERE/'axillary_replay.hpp').read_bytes()),scope='delayed_type1_mechanism2_lp1_nonendpoint_axillary_bernoulli_float32_point4; negative_endpoint_residences',uniform_capacity=256,event_capacity=512,column_count=16)


def bind(toolroot:Path):
    for name in ['capture_mechanisms.py','oracle_trace.hpp','capture_replay.py']:
        if(toolroot/name).read_bytes()!=(HERE/name).read_bytes():raise ValueError('dependency changed')
    if(toolroot/'negative_endpoint_replay.hpp').read_bytes()!=(HERE/'axillary_replay.hpp').read_bytes():raise ValueError('new header changed')
    core.HERE=toolroot;core.__file__=__file__;core.VERSION=VERSION;core.COLUMNS=COLUMNS
    core.replay_patches=patches;core.record_values=lambda path:capacity.chunked(path,capacity._original_record);core.tape_rows=tape_rows;core.validate_rows=validate_for_legacy_capture


def build(args):
    source=args.source_root.resolve();target=args.build_root.resolve()
    if target==source or target.is_relative_to(source)or target.exists():raise ValueError('new build outside original source required')
    tools=target.with_name(target.name+'-axillary-tools')
    if tools.exists():raise ValueError('new tools directory required')
    tools.mkdir(parents=True)
    for name in ['capture_mechanisms.py','oracle_trace.hpp','capture_replay.py']:shutil.copyfile(HERE/name,tools/name)
    shutil.copyfile(HERE/'axillary_replay.hpp',tools/'negative_endpoint_replay.hpp');bind(tools);core.build(args)
    shutil.copytree(tools,target/'wrapper-tools');path=target/'build-manifest.json';manifest=json.loads(path.read_text());manifest['axillary_extension']=provenance();core.legacy.write_json(path,manifest)


def capture(args):
    root=args.build_root.resolve();manifest=json.loads((root/'build-manifest.json').read_text())
    if manifest.get('axillary_extension')!=provenance():raise ValueError('new observer identity differs')
    bind(root/'wrapper-tools');core.capture(args)
    path=args.output_root.resolve()/'capture-manifest.json';cap=json.loads(path.read_text());cap['base_oracle']=cap['oracle'];cap['oracle']=ORACLE;cap['axillary_extension']=provenance();terminal=next(json.loads(line)for line in(args.output_root.resolve()/'raw.jsonl').read_text().splitlines()if json.loads(line)['record_kind']=='endpoint_terminal');cap['stop_kind']=terminal['stop_kind'];core.legacy.write_json(path,cap)


def main()->int:
    p=argparse.ArgumentParser(description=__doc__);sub=p.add_subparsers(dest='operation',required=True)
    b=sub.add_parser('build');b.add_argument('--source-root',type=Path,required=True);b.add_argument('--build-root',type=Path,required=True)
    for mode in ['record','replay']:
        r=sub.add_parser(mode)
        for name in ['build-root','input','output-root']:r.add_argument('--'+name,type=Path,required=True)
        r.add_argument('--uniform-tape'if mode=='replay'else'--uniform-values',type=Path,required=True);r.add_argument('--stage',type=float,required=True);r.add_argument('--seed',type=int,required=True)
    args=p.parse_args()
    try:(build if args.operation=='build'else capture)(args)
    except(ValueError,OSError,subprocess.SubprocessError,json.JSONDecodeError,IndexError)as error:
        print('axillary replay error: '+str(error),file=sys.stderr);return 1
    return 0
if __name__=='__main__':raise SystemExit(main())
