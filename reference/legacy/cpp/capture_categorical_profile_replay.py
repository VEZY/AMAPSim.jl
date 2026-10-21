#!/usr/bin/env python3
"""Opt-in native sequential cumulative transition at delayed Markov LP1 only.

Weights and CDF are observed without normalization or clamping. A negative
residual is retained as a legacy transition, not called a valid probability PMF.
"""
from __future__ import annotations
import hashlib,json,types
from pathlib import Path
HERE=Path(__file__).resolve().parent
ORACLE='native_cpp_categorical_profile_source'
PARENT_SHA256='d47091e325ccbfcbddc31bb9e5bd4c13b3e4302e84df426a462ba9b5ee91ff74'
PARENT_HEADER_SHA256='94bd783f3f3ef6a00b30036c5a431bff9b10f0d253ba10335aeeadf2cb5f5615'
PARENT_EXTRACTOR_SHA256='5fff460ebbf2dd9feab97e07e2accdcd9986d7f9d10889b04e3a3cac0545193c'
_LOADED=None

def digest(raw):return hashlib.sha256(raw).hexdigest()
def pinned(name,expected):
 raw=(HERE/name).read_bytes()
 if digest(raw)!=expected:raise ValueError('immutable parent changed '+name)
 return raw

def derive_header():
 raw=pinned('interpolated_axillary_replay.hpp',PARENT_HEADER_SHA256);text=raw.decode();edits=[]
 oldformat=' '.join(['%lf']*16)+' %c';newformat=' '.join(['%lf']*20)+' %c'
 for old,new in [('std::vector<double> row(s.replay?16:1)','std::vector<double> row(s.replay?20:1)'),(oldformat,newformat),('&row[15],&extra','&row[15],&row[16],&row[17],&row[18],&row[19],&extra'),('\\"bearer_reference_age\\":%.17g%s','\\"bearer_reference_age\\":%.17g,\\"probability_0\\":0,\\"probability_1\\":0,\\"probability_2\\":0,\\"categorical_old_state\\":-1%s')]:
  if text.count(old)!=1:raise ValueError('header derivation anchor differs '+old)
  text=text.replace(old,new,1);edits.append(dict(old=old,new=new,match_count=1))
 support=(HERE/'categorical_support.hpp').read_bytes();assert text.count('#endif')==1
 changed=text.replace('#endif',support.decode()+'\n#endif').encode()
 return changed,dict(parent_header_sha256=PARENT_HEADER_SHA256,support_sha256=digest(support),derived_header_sha256=digest(changed),edits=edits,column_count=20,scope='testDelayedRamification source1262 LP1 native finite cumulative transition; no clamp/normalization')

def load_parent():
 raw=pinned('capture_interpolated_axillary_profile_replay.py',PARENT_SHA256);pinned('extract_interpolated_axillary_profile_replay.py',PARENT_EXTRACTOR_SHA256)
 text=raw.decode();old="HERE/'interpolated_axillary_replay.hpp'";new="HERE/'categorical_replay.hpp'"
 if text.count(old)!=2:raise ValueError('parent binding anchor differs')
 source=text.replace(old,new).encode();module=types.ModuleType('_amapsim_categorical_interpolated_parent');module.__file__=__file__
 exec(compile(source,str(HERE/'categorical_parent.derived.py'),'exec'),module.__dict__)
 return module,dict(parent_producer_sha256=PARENT_SHA256,parent_extractor_sha256=PARENT_EXTRACTOR_SHA256,derived_parent_sha256=digest(source),old=old,new=new,match_count=2)
parent,PARENT_DERIVATION=load_parent()
base=parent.base

def patches(copied,original):
 edits=original(copied)
 transforms=[('VitisModels/AmapSimMod/RamifEngineAMAP.cpp',ramif),('VitisCore/randomFct.cpp',random),('VitisCore/mersenne.cpp',mersenne)]
 for name,transform in transforms:
  path=copied/name;before=path.read_bytes();after=transform(before.decode('latin1')).encode('latin1');path.write_bytes(after);edits.append(dict(path=name,kind='actual_native_cumulative_transition_observer',before_sha256=digest(before),replay_sha256=digest(after)))
 return edits

def once(text,old,new):
 if text.count(old)!=1:raise ValueError('source observer anchor differs '+old)
 return text.replace(old,new,1)

def ramif(text):
 start=text.index('char RamifEngineAMAP::testDelayedRamification(');end=text.index('char RamifEngineAMAP::testCycleDelayedRamification(',start);part=text[start:end]
 part=once(part,'long    poselemret,poselemPrev;','const unsigned char oracle_input_old_state=oldstate;\n long    poselemret,poselemPrev;')
 anchor='res = (char)cumulativeLaw (theBranc->getPlant(),prob, 3,  RANDMARKOVR);'
 context='oracle_categorical_context(theBranc,Scheduler::instance()->getTopClock(),theBud->birthTime,theBud->getGrowth()->phyAgeRef,phyAge,theBranc->getCurrentGuIndex(),int(theBranc->getCurrentCycleIndexWithinGu()),theBranc->getTestIndexWithinGu(),lpIndex+1,direction,poselemret,oldstate,oracle_input_old_state,theBranc->getCurrentZoneIndex(),theBranc->getTestNumberWithinGu());\n '
 part=once(part,anchor,context+anchor);part=once(part,'return(res);','oracle_categorical_semantic((unsigned char)res);\n return(res);')
 return text[:start]+part+text[end:]

def random(text):
 start=text.index('long  cumulativeLaw(');end=text.index('long bernouilli ',start);part=text[start:end]
 part=once(part,'oracle_endpoint_unsupported("categorical",nbstate,cumul[0],0);','if(!oracle_categorical_begin(proba,cumul,nbstate))oracle_endpoint_unsupported("categorical",nbstate,cumul[0],0);')
 for result in [0,1,2]:part=once(part,f'return ({result});',f'{{oracle_categorical_shortcut(proba,cumul,nbstate,{result});return ({result});}}')
 part=once(part,'return(i);','oracle_categorical_end(limit,i);\n return(i);')
 return text[:start]+part+text[end:]

def mersenne(text):return once(text,'if (oracle_endpoint_next(oracle_uniform_value))','if (oracle_categorical_or_endpoint_next(oracle_uniform_value))')

def active():
 global _LOADED
 if _LOADED is not None:return _LOADED
 import categorical_replay_validation as validation
 header,metadata=derive_header()
 if(HERE/'categorical_replay.hpp').read_bytes()!=header:raise ValueError('new header differs')
 parent.derive_header=lambda:(header,metadata)
 ax=parent.active();ax.ORACLE=ORACLE;original_patches=ax.patches;ax.patches=lambda copied:patches(copied,original_patches)
 ax.COLUMNS=validation.COLUMNS;ax.tape_rows=validation.tape_rows;ax.validate_rows=validation.validate_rows
 # Existing exit-status adapter delegates to the new validator through its
 # module global, preserving raw uniform_budget rather than relabeling evidence.
 original_provenance=ax.provenance
 def provenance():
  result=original_provenance();result.update(oracle=ORACLE,column_count=20,scope='native sequential cumulative transition at testDelayedRamification1262 LP1; previous residences/axillary calls unchanged',categorical_extension=dict(parent=PARENT_DERIVATION,header=metadata,validation_sha256=digest(Path(validation.__file__).read_bytes())))
  return result
 ax.provenance=provenance;_LOADED=ax;return ax

def __getattr__(name):return getattr(active(),name)
def main():return active().main()
if __name__=='__main__':raise SystemExit(main())
