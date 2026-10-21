#!/usr/bin/env python3
"""Bounded Rauh-only Cycle135 positive-binomial single-trial source observer."""
from __future__ import annotations
import hashlib,types
from pathlib import Path
HERE=Path(__file__).resolve().parent
ORACLE='native_cpp_rauh_stage2_profile_source'
PARENT_SHA256='955a3cc28529541166ec9b4e5607a496d1883b74ba913c6e80c19a0d6e82a33f'
PARENT_HEADER_SHA256='a8c899b3eb479f10303a0171f69342d8f2b002e648129d04c8f0c36508e1724f'
PARENT_EXTRACTOR_SHA256='1f7b019f73faba401fc603d7a96b0b9533cbf6dbc34d6321adbb186aed14fec9'
_LOADED=None

def digest(raw):return hashlib.sha256(raw).hexdigest()
def pinned(name,sha):
 raw=(HERE/name).read_bytes()
 if digest(raw)!=sha:raise ValueError('immutable parent changed '+name)
 return raw

def derive_header():
 raw=pinned('categorical_replay.hpp',PARENT_HEADER_SHA256);support=(HERE/'rauh_stage2_support.hpp').read_bytes();text=raw.decode()
 if text.count('#endif')!=1:raise ValueError('header suffix anchor differs')
 changed=text.replace('#endif',support.decode()+'\n#endif').encode();return changed,dict(parent_header_sha256=PARENT_HEADER_SHA256,support_sha256=digest(support),derived_header_sha256=digest(changed),column_count=20,scope='Rauh CycleAMAP135 positive binodec; stochastic rounded_n1 only; no active axillary/categorical lane')

def load_parent():
 raw=pinned('capture_categorical_profile_replay.py',PARENT_SHA256);pinned('extract_categorical_profile_replay.py',PARENT_EXTRACTOR_SHA256)
 old="HERE/'categorical_replay.hpp'";new="HERE/'rauh_stage2_replay.hpp'";text=raw.decode()
 if text.count(old)!=2:raise ValueError('parent header binding anchor differs')
 source=text.replace(old,new).encode();module=types.ModuleType('_amapsim_rauh_categorical_parent');module.__file__=__file__;exec(compile(source,str(HERE/'rauh_parent.derived.py'),'exec'),module.__dict__)
 return module,dict(parent_producer_sha256=PARENT_SHA256,parent_extractor_sha256=PARENT_EXTRACTOR_SHA256,derived_parent_sha256=digest(source),old=old,new=new,match_count=2)
parent,PARENT_DERIVATION=load_parent()
base=parent.base

def once(text,old,new):
 if text.count(old)!=1:raise ValueError('Rauh source observer anchor differs '+old)
 return text.replace(old,new,1)

def cycle(text):
 anchor='PreformEntnNumber = binodec ((Plant*)theBranc->getPlant(), prefn, prefp, prefd);'
 context='oracle_rauh_context(theBranc,Scheduler::instance()->getTopClock(),theBranc->getBud()->birthTime,theBranc->getBud()->groEngine->phyAgeRef,phyAgeLoc,theBranc->getCurrentGuIndex(),index,theBranc->getTestIndexWithinGu(),index,maxTest,int(okZ2),theBranc->getTestNumberWithinGu());\n '
 return once(text,anchor,context+anchor+'\n oracle_rauh_clear();')

def random(text):
 text=once(text,'succes = t = 0;','const float oracle_requested_n=n;\n succes = t = 0;')
 text=once(text,'for (i=0; i<n; i++)','oracle_rauh_binomial_begin(oracle_requested_n,n,p,d);\n for (i=0; i<n; i++)')
 old='if (bernouilli(plt,p))'
 if text.count(old)!=2:raise ValueError('native positive trial/comment anchors differ')
 text=text.replace(old,'if ((oracle_rauh_trial(i+1),bernouilli(plt,p)))',1)
 text=once(text,'return (t+d);','oracle_rauh_binomial_end((long)n,t,t+d);\n return (t+d);')
 text=once(text,'if (!oracle_axillary_begin(p)) oracle_endpoint_unsupported("bernoulli",1,p,0);','if (!oracle_rauh_bernoulli_begin(p)) oracle_endpoint_unsupported("bernoulli",1,p,0);')
 for result in [0,1]:text=once(text,f'oracle_axillary_end(t,{result});',f'oracle_rauh_or_axillary_end(t,{result});')
 text=once(text,'if(!oracle_categorical_begin(proba,cumul,nbstate))oracle_endpoint_unsupported("categorical",nbstate,cumul[0],0);','oracle_rauh_stop_categorical(proba,cumul,nbstate);')
 return text

def mersenne(text):return once(text,'if (oracle_categorical_or_endpoint_next(oracle_uniform_value))','if (oracle_rauh_or_previous_next(oracle_uniform_value))')

def patches(copied,original):
 edits=original(copied)
 for name,transform in [('VitisModels/AmapSimMod/CycleAMAP.cpp',cycle),('VitisCore/randomFct.cpp',random),('VitisCore/mersenne.cpp',mersenne)]:
  path=copied/name;before=path.read_bytes();after=transform(before.decode('latin1')).encode('latin1');path.write_bytes(after);edits.append(dict(path=name,kind='actual_Cycle135_single_trial_binodec_observation',before_sha256=digest(before),replay_sha256=digest(after)))
 return edits

def active():
 global _LOADED
 if _LOADED is not None:return _LOADED
 import rauh_stage2_replay_validation as validation
 header,metadata=derive_header()
 if(HERE/'rauh_stage2_replay.hpp').read_bytes()!=header:raise ValueError('Rauh header differs')
 parent.derive_header=lambda:(header,metadata)
 ax=parent.active();ax.ORACLE=ORACLE;original_patches=ax.patches;ax.patches=lambda copied:patches(copied,original_patches)
 ax.COLUMNS=validation.COLUMNS;ax.tape_rows=validation.tape_rows;ax.validate_rows=validation.validate_rows
 original_provenance=ax.provenance
 def provenance():
  result=original_provenance();result.update(oracle=ORACLE,column_count=20,scope='Rauh Cycle135 positive binodec rounded_n1 and endpoint residences only',rauh_extension=dict(parent=PARENT_DERIVATION,header=metadata,validation_sha256=digest(Path(validation.__file__).read_bytes())))
  return result
 ax.provenance=provenance;original_capture=ax.capture
 def capture(args):
  if digest(args.input.resolve().read_bytes())!=ax.core.INPUT_SHA256['rauh']:raise ValueError('new lane accepts unchanged authentic Rauh only')
  return original_capture(args)
 ax.capture=capture;_LOADED=ax;return ax

def __getattr__(name):return getattr(active(),name)
def main():return active().main()
if __name__=='__main__':raise SystemExit(main())
