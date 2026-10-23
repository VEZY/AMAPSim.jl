import json,math,hashlib
from pathlib import Path
root=Path(__file__).resolve().parent
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def unit(v):return[x/math.sqrt(dot(v,v))for x in v]
def cross(a,b):return[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]
results=[]
for line in(root/'raw.jsonl').read_text().splitlines():
 row=json.loads(line);main=unit(row['main']);projection=dot(main,row['secondary']);secondary=unit([x-projection*y for x,y in zip(row['secondary'],main)]);normal=unit(cross(main,secondary));row['proper_boundary']={'main':main,'secondary':secondary,'normal':normal};row['max_raw_gram_deviation']=max(abs(dot(row[a],row[b])-(a==b))for a in('main','secondary','normal')for b in('main','secondary','normal'));results.append(row)
(root/'expectations.json').write_text(json.dumps(results,indent=2)+'\n')
source=Path('/Users/rvezy/Documents/dev/AMAPSim/amapsim/thevitisnew/src')
files=['VitisCore/Matrix.cpp','VitisCore/Vector.cpp','VitisCore/Archive.cpp','VitisCore/VitisObject.cpp','VitisCore/Include/UtilMath.h','VitisCore/VitisConfig.cpp','VitisModels/AmapSimMod/GeomBrancAMAP.cpp']
receipt=dict(kind='native_cpp_tiny_frame_observer',julia_executed=False,random_draws=0,image_sha256='sha256:7fdd5dc27e319623cb87a34be40eb4a6775933076fd1ae04e83966ddf02e7cf8',native_sources={name:sha(source/name)for name in files},harness_sha256=sha(root/'oracle.cpp'),raw_sha256=sha(root/'raw.jsonl'),expectations_sha256=sha(root/'expectations.json'),boundary_derivation_sha256=sha(Path(__file__)),first_projection_target=[0,0,100],final_projection_target=[0,0,1],scientific_boundary='native original Vector3/Matrix4/projection_plan operations; copied source-level mode8/insertion sequence; Gram-Schmidt boundary values derived separately in Python, not native proper frames')
(root/'provenance.json').write_text(json.dumps(receipt,indent=2,sort_keys=True)+'\n')
for row in results:
 print(row['name'],'gram',row['max_raw_gram_deviation'],'proper_main',row['proper_boundary']['main'])
