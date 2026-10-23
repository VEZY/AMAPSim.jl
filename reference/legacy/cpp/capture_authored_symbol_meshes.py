#!/usr/bin/env python3
"""Redistributable original-C++ SMB oracle with entirely authored tiny shapes."""
from __future__ import annotations
import argparse
import hashlib
import json
import math
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import time
import capture_mechanisms as legacy
from extract_mechanisms import toml_bytes

HERE = Path(__file__).resolve().parent

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def unit(v):
    norm = math.sqrt(sum(x*x for x in v))
    return [x/norm for x in v]

def authored():
    leaf = dict(name="quad-leaf", dta_label="authored_leaflike", vertices=
        [[0,0,-0.25],[1,0,-0.25],[1,0,0.25],[0,0,0.25]],
        polygons=[[0,1,2,3]], normals=[[0,-1,0]]*4)
    ring = [[0,0.5,0],[0,0,0.5],[0,-0.5,0],[0,0,-0.5]]
    cylinder = dict(name="capped-cylinder", dta_label="authored_capped_woodlike",
        vertices=ring+[[1,y,z] for _,y,z in ring],
        polygons=[[i,(i+1)%4,(i+1)%4+4,i+4] for i in range(4)]+[[3,2,1,0],[4,5,6,7]],
        normals=[[0,2*y,2*z] for _,y,z in ring]*2)
    vertices = [[0,0,0],[1,0,0],[0.5,0.5,0],[0.5,0,0.5],[0.5,-0.5,0],[0.5,0,-0.5]]
    polygons = []
    for tip in (0,1):
        for i in range(4):
            face = [tip,2+i,2+(i+1)%4]
            a,b,c = (vertices[j] for j in face)
            u,v = [b[k]-a[k] for k in range(3)],[c[k]-a[k] for k in range(3)]
            normal = [u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
            center = [sum(vertices[j][k] for j in face)/3-(0.5 if k==0 else 0) for k in range(3)]
            if sum(x*y for x,y in zip(normal,center)) < 0:
                face[1],face[2] = face[2],face[1]
            polygons.append(face)
    fruit = dict(name="octahedron-fruit", dta_label="authored_fruitlike", vertices=vertices,
        polygons=polygons, normals=[unit([x-0.5,y,z]) for x,y,z in vertices])
    return [leaf,cylinder,fruit]

def smb_bytes(shape):
    data = struct.pack(">ii", len(shape["polygons"]), len(shape["vertices"]))
    for face in shape["polygons"]:
        data += struct.pack(">iHH",len(face),0,2)
        for index in face:
            data += struct.pack(">iiH",0,index,0)
    for vertex,normal in zip(shape["vertices"],shape["normals"]):
        data += struct.pack(">9f",*normal,*vertex,vertex[0],vertex[2]+0.5,0)
    return data

def capture(source, destination):
    if destination.exists():
        raise ValueError("new fixture directory required")
    native_files = ["VitisPlugins/OutputObj/Symbole.h", "VitisPlugins/OutputObj/common.h",
        "VitisPlugins/OutputObj/common.cpp", "VitisPlugins/OutputObj/ObjFormat.cpp"]
    native_hashes = {name:sha(source/name) for name in native_files}
    shapes = authored()
    assets,cases,raws = [],[],[]
    process_seconds = 0.0
    def run(command, **kwargs):
        nonlocal process_seconds
        start = time.monotonic()
        try:
            return subprocess.run(command,timeout=min(30-process_seconds,kwargs.pop("timeout",30)),**kwargs)
        finally:
            process_seconds += time.monotonic()-start
    with tempfile.TemporaryDirectory(prefix="amapsim-authored-symbols-",dir="/private/tmp") as tmp:
        work = Path(tmp)
        shutil.copyfile(HERE/"smb_symbol_observer.cpp",work/"smb_symbol_observer.cpp")
        command = legacy.docker_prefix(legacy.IMAGE,[(source,"/native",True),(work,"/work",False)])
        flags = ["-std=gnu++11","-O0","-fpermissive","-w","-I/native/VitisPlugins/OutputObj",
            "/work/smb_symbol_observer.cpp","/native/VitisPlugins/OutputObj/common.cpp","-o","/work/smb-symbol"]
        result = run(command+["g++",legacy.IMAGE,*flags],capture_output=True)
        if result.returncode:
            raise RuntimeError(result.stderr.decode(errors="replace")[-2000:])
        for index,shape in enumerate(shapes):
            path=work/(shape["name"]+".smb")
            path.write_bytes(smb_bytes(shape))
            length,bottom,top = [(5,2,1),(8,2,2),(4,1.5,0.7)][index]
            request = dict(name="authored-"+shape["name"],asset_name=shape["name"],scope="authored_native_parser_oracle",
                profile="authored",axis_id=0,axis_internode_index_zero_based=-1,symbol_id=0,
                resource_name=shape["name"],dta_label=shape["dta_label"],source_length_cm=length,
                bottom_diameter_cm=bottom,top_diameter_cm=top,source_main=[0.36,0.48,0.8],
                source_secondary=[0.8,-0.6,0],source_normal=[0.48,0.64,-0.6],source_base_cm=[3,-2,1])
            arguments = ["/work/"+path.name,request["name"],str(bottom),str(top),str(length)]
            arguments += [str(x) for field in ("source_main","source_secondary","source_normal","source_base_cm") for x in request[field]]
            command = legacy.docker_prefix(legacy.IMAGE,[(source,"/native",True),(work,"/work",True)])
            first = run(command+["/work/smb-symbol",legacy.IMAGE,*arguments],check=True,capture_output=True)
            second = run(command+["/work/smb-symbol",legacy.IMAGE,*arguments],check=True,capture_output=True)
            if first.stderr or second.stderr or first.stdout != second.stdout:
                raise ValueError("authored native capture repetition differs")
            raws.append(first.stdout)
            observed = json.loads(first.stdout)
            fields=("reference_vertices","reference_normals","uv","native_polygons","face_types","face_dimensions")
            assets.append(dict(name=shape["name"],resource_sha256=sha(path),dta_label=shape["dta_label"],
                **{key:observed.pop(key) for key in fields}))
            cases.append(dict(request,**observed))
        binary_hash=sha(work/"smb-symbol")
    if native_hashes != {name:sha(source/name) for name in native_files}:
        raise ValueError("native source changed")
    destination.mkdir(parents=True)
    inputs=dict(schema_version=1,origin="entirely authored geometric inputs; no historical SMB resource copied",shapes=shapes)
    (destination/"authored_inputs.toml").write_bytes(toml_bytes(inputs))
    (destination/"native_meshes.jsonl").write_bytes(b"".join(raws))
    (destination/"inventory.toml").write_bytes(toml_bytes(dict(schema_version=1,
        kind="authored_shape_oracle_no_native_plant_owners",profiles=[],instances=[])))
    tool_names=[Path(__file__).name,"smb_symbol_observer.cpp","capture_mechanisms.py","extract_mechanisms.py"]
    tools=[dict(path="reference/legacy/cpp/"+name,sha256=sha(HERE/name))for name in tool_names]
    document=dict(schema_version=1,expected_data_origin="original_cpp_Symbole_on_authored_inputs",
        length_unit="m",area_unit="m^2",source_length_unit="cm",polygon_index_base=1,
        reference_vertex_unit="normalized authored symbol coordinate; physical length after taper/matrix/export",
        native_coordinate_contract="native world (-x,z,-y)/100; final Symbole assignments overwrite earlier block",
        native_matrix_layout="row-major 3x4; columns(main*length,normal,secondary,translation), with ObjFormat(y,-x,z) rows",
        taper_formula="dilat=x*(top-bottom)+bottom; local=(x,y*dilat,z*dilat)",
        normal_contract="native forward transform and normalize, not geometric inverse-transpose normal",
        triangulation_contract="native polygon boundaries retained; portable triangle fans are independently derived",
        assets=assets,cases=cases,native_provenance_path="provenance.json",tools=tools,
        artifacts=[dict(path=name,sha256=sha(destination/name))for name in
            ("authored_inputs.toml","native_meshes.jsonl","inventory.toml")])
    (destination/"reference.toml").write_bytes(toml_bytes(document))
    receipt=dict(schema_version=1,image_sha256=legacy.IMAGE,native_sources=native_hashes,
        process_budget_seconds=30,cumulative_process_seconds=process_seconds,binary_sha256=binary_hash,
        two_identical_materializations_per_case=True,random_draws=0,owner_count=0,asset_count=3,case_count=3,
        redistribution_scope="only entirely authored geometric inputs and their independent native observations",
        tools=tools,artifacts={name:sha(destination/name)for name in
            ("authored_inputs.toml","reference.toml","inventory.toml","native_meshes.jsonl")})
    (destination/"provenance.json").write_text(json.dumps(receipt,indent=2,sort_keys=True)+"\n")
    index=dict(schema_version=1,kind="authored_cpp_symbol_mesh_reference",owner_count=0,asset_count=3,case_count=3,
        artifacts=[dict(path=name,sha256=sha(destination/name))for name in
            ("authored_inputs.toml","reference.toml","inventory.toml","native_meshes.jsonl","provenance.json")],tools=tools)
    (destination/"index.toml").write_bytes(toml_bytes(index))
    print(json.dumps(dict(output=str(destination),process_seconds=process_seconds,
        index_sha256=sha(destination/"index.toml"),reference_sha256=sha(destination/"reference.toml"))))

if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",required=True,type=Path)
    parser.add_argument("--output",required=True,type=Path)
    args=parser.parse_args()
    capture(args.source.resolve(),args.output.resolve())
