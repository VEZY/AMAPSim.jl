#!/usr/bin/env python3
"""Audit native symbol polygons without modifying or exporting their coordinates.

Python 3.11+ and its standard library are sufficient. For example::

    python3 dev/mesh_polygon_audit.py --reference path/to/reference.toml \
        --output path/to/polygon-audit.json

The result contains scalar diagnostics and authored polygon indices. It audits
an explicit observer fan; it does not infer the native GPU triangulation.
"""

import argparse
import hashlib
import json
import math
from pathlib import Path
import tomllib

EPS32 = 2.0 ** -23
FLOOR = 1.0e-12

def dot(a,b): return sum(x*y for x,y in zip(a,b))
def sub(a,b): return [x-y for x,y in zip(a,b)]
def norm(a): return math.sqrt(dot(a,a))
def cross(a,b): return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]
def cross2(a,b): return a[0]*b[1]-a[1]*b[0]
def eigenvectors_symmetric(matrix):
    a=[row[:] for row in matrix]
    v=[[float(i==j) for j in range(3)] for i in range(3)]
    for _ in range(64):
        p,q=max(((0,1),(0,2),(1,2)),key=lambda ij:abs(a[ij[0]][ij[1]]))
        if abs(a[p][q]) <= 1e-15*max(max(abs(a[i][i]) for i in range(3)),1e-300): break
        phi=0.5*math.atan2(2*a[p][q],a[q][q]-a[p][p]); c=math.cos(phi); s=math.sin(phi)
        app,aqq,apq=a[p][p],a[q][q],a[p][q]
        for k in range(3):
            if k not in (p,q):
                akp,akq=a[k][p],a[k][q]
                a[k][p]=a[p][k]=c*akp-s*akq
                a[k][q]=a[q][k]=s*akp+c*akq
        a[p][p]=c*c*app-2*s*c*apq+s*s*aqq
        a[q][q]=s*s*app+2*s*c*apq+c*c*aqq
        a[p][q]=a[q][p]=0.0
        for k in range(3):
            vkp,vkq=v[k][p],v[k][q]
            v[k][p]=c*vkp-s*vkq; v[k][q]=s*vkp+c*vkq
    order=sorted(range(3),key=lambda i:a[i][i])
    return [(a[i][i],[v[k][i] for k in range(3)]) for i in order]

def segment_relation(a,b,c,d,length_tol,area_tol):
    orient=lambda p,q,r:cross2(sub(q,p),sub(r,p))
    o1,o2,o3,o4=orient(a,b,c),orient(a,b,d),orient(c,d,a),orient(c,d,b)
    if ((o1>area_tol and o2 < -area_tol) or (o1 < -area_tol and o2>area_tol)) and ((o3>area_tol and o4 < -area_tol) or (o3 < -area_tol and o4>area_tol)):
        return 'proper_crossing'
    def on_segment(p,q,r):
        return abs(orient(p,q,r))<=area_tol and all(min(p[k],q[k])-length_tol<=r[k]<=max(p[k],q[k])+length_tol for k in range(2))
    if max(abs(o) for o in (o1,o2,o3,o4)) <= area_tol:
        axis=max(range(2),key=lambda k:max(abs(a[k]-b[k]),abs(c[k]-d[k])))
        overlap=min(max(a[axis],b[axis]),max(c[axis],d[axis]))-max(min(a[axis],b[axis]),min(c[axis],d[axis]))
        if overlap > length_tol: return 'collinear_overlap'
    if any((on_segment(a,b,c),on_segment(a,b,d),on_segment(c,d,a),on_segment(c,d,b))):
        return 'nonadjacent_touch'
    return None

def polygon_metrics(vertices,indices):
    pts=[vertices[i-1] for i in indices]; n=len(pts)
    mean=[sum(p[k] for p in pts)/n for k in range(3)]
    local=[sub(p,mean) for p in pts]
    span=norm([max(p[k] for p in pts)-min(p[k] for p in pts) for k in range(3)])
    coordinate_scale=max((abs(x) for p in pts for x in p),default=0.0)
    length_tol=max(FLOOR,8*EPS32*max(span,coordinate_scale))
    area_tol=length_tol*max(span,length_tol)
    covariance=[[sum(p[i]*p[j] for p in local) for j in range(3)] for i in range(3)]
    eigen=eigenvectors_symmetric(covariance); normal=eigen[0][1]; u=eigen[2][1]; v=cross(normal,u)
    points2=[[dot(p,u),dot(p,v)] for p in local]
    nonplanarity=max(abs(dot(p,normal)) for p in local)
    turns=[cross2(sub(points2[(i+1)%n],points2[i]),sub(points2[(i+2)%n],points2[(i+1)%n])) for i in range(n)]
    concave=any(t>area_tol for t in turns) and any(t < -area_tol for t in turns)
    relations={'proper_crossing':0,'collinear_overlap':0,'nonadjacent_touch':0}
    for i in range(n):
        for j in range(i+1,n):
            if j==i+1 or (i==0 and j==n-1): continue
            relation=segment_relation(points2[i],points2[(i+1)%n],points2[j],points2[(j+1)%n],length_tol,area_tol)
            if relation: relations[relation]+=1
    fan_normals=[cross(sub(pts[i],pts[0]),sub(pts[i+1],pts[0])) for i in range(1,n-1)]
    fan_areas=[norm(x)/2 for x in fan_normals]
    degenerate=sum(a<=area_tol for a in fan_areas)
    fan_projected=sum(abs(dot(x,normal))/2 for x in fan_normals)
    boundary_projected=abs(sum(cross2(points2[i],points2[(i+1)%n]) for i in range(n)))/2
    discrepancy=fan_projected-boundary_projected
    return dict(nonplanarity=nonplanarity,relative_nonplanarity=nonplanarity/span if span else 0,
        nonplanar=nonplanarity>length_tol, concave=concave, **relations,
        fan_area_3d=sum(fan_areas),
        fan_triangles=len(fan_areas),degenerate_fan_triangles=degenerate,
        zero_length_edges=sum(norm(sub(pts[(i+1)%n],pts[i]))<=length_tol for i in range(n)),
        fan_projected_area_excess=discrepancy,fan_coverage_mismatch=discrepancy>area_tol*max(1,n-2),
        max_length_tolerance=length_tol,max_area_tolerance=area_tol)

def aggregate(name,vertices,polygons,unit,scope=None):
    rows=[polygon_metrics(vertices,p) for p in polygons]
    result=dict(name=name,scope=scope,length_unit=unit,polygon_count=len(rows),vertex_count=len(vertices),
        face_arities=sorted(set(map(len,polygons))),
        max_nonplanarity=max((r['nonplanarity'] for r in rows),default=0),
        max_relative_nonplanarity=max((r['relative_nonplanarity'] for r in rows),default=0),
        nonplanar_polygons=sum(r['nonplanar'] for r in rows),concave_polygons=sum(r['concave'] for r in rows),
        proper_crossing_polygons=sum(r['proper_crossing']>0 for r in rows),
        collinear_overlap_polygons=sum(r['collinear_overlap']>0 for r in rows),
        nonadjacent_touch_polygons=sum(r['nonadjacent_touch']>0 for r in rows),
        fan_coverage_mismatch_polygons=sum(r['fan_coverage_mismatch'] for r in rows),
        degenerate_fan_polygons=sum(r['degenerate_fan_triangles']>0 for r in rows),
        degenerate_fan_triangles=sum(r['degenerate_fan_triangles'] for r in rows),
        fan_triangle_count=sum(r['fan_triangles'] for r in rows),zero_length_edges=sum(r['zero_length_edges'] for r in rows),
        nonadjacent_crossing_pairs=sum(r['proper_crossing'] for r in rows),
        nonadjacent_overlap_pairs=sum(r['collinear_overlap'] for r in rows),
        nonadjacent_touch_pairs=sum(r['nonadjacent_touch'] for r in rows),
        max_fan_projected_area_excess=max((r['fan_projected_area_excess'] for r in rows),default=0),
        max_length_tolerance=max((r['max_length_tolerance'] for r in rows),default=0),
        max_area_tolerance=max((r['max_area_tolerance'] for r in rows),default=0))
    result['defect_polygon_indices_one_based']={key:[i+1 for i,r in enumerate(rows) if r[key]] for key in ['nonplanar','concave','proper_crossing','collinear_overlap','nonadjacent_touch','degenerate_fan_triangles','fan_coverage_mismatch','zero_length_edges'] if any(r[key] for r in rows)}
    # Two diagonals of an authored quadrilateral define two triangle surfaces.
    # Neither is called a native GPU tessellation. For a concave polygon one
    # choice may not be a valid triangulation, hence retain validity labels.
    alternate=[]
    for face_index,(indices,row) in enumerate(zip(polygons,rows),1):
        if len(indices)!=4: continue
        a,b,c,d=[vertices[i-1] for i in indices]
        alternative_areas=[norm(cross(sub(c,b),sub(d,b)))/2,
                           norm(cross(sub(d,b),sub(a,b)))/2]
        fan_area=row['fan_area_3d']; other=sum(alternative_areas); delta=other-fan_area
        alternate.append(dict(polygon_index_one_based=face_index,
            fan_area=fan_area,other_diagonal_area=other,area_delta=delta,
            absolute_area_delta=abs(delta),
            relative_area_delta=abs(delta)/fan_area if fan_area else (0.0 if other==0 else None),
            exceeds_face_area_tolerance=abs(delta)>row['max_area_tolerance'],
            nonplanar=row['nonplanar'],concave=row['concave'],
            projected_boundary_crossing=row['proper_crossing']>0,
            alternate_degenerate_triangles=sum(x<=row['max_area_tolerance'] for x in alternative_areas)))
    fan_total=sum(row['fan_area_3d'] for row in rows)
    delta_total=sum(x['area_delta'] for x in alternate)
    result['quad_alternative_diagonal']=dict(
        contract='Triangle areas of (1,2,3)+(1,3,4) versus (2,3,4)+(2,4,1); nonquad fan faces unchanged. No native triangulation inferred.',
        area_unit='m^2' if unit=='m' else 'normalized_symbol_coordinate^2',
        quad_count=len(alternate),
        area_different_quad_count=sum(x['exceeds_face_area_tolerance'] for x in alternate),
        nonplanar_quad_count=sum(x['nonplanar'] for x in alternate),
        concave_quad_count=sum(x['concave'] for x in alternate),
        projected_boundary_crossing_quad_count=sum(x['projected_boundary_crossing'] for x in alternate),
        alternate_degenerate_triangles=sum(x['alternate_degenerate_triangles'] for x in alternate),
        original_fan_area_total=fan_total,
        other_quad_diagonal_area_total=fan_total+delta_total,
        sum_signed_area_delta=delta_total,
        sum_absolute_quad_area_delta=sum(x['absolute_area_delta'] for x in alternate),
        max_face_absolute_area_delta=max((x['absolute_area_delta'] for x in alternate),default=0.0),
        max_face_relative_area_delta=max((x['relative_area_delta'] for x in alternate if x['relative_area_delta'] is not None),default=0.0),
        differing_polygon_indices_one_based=[x['polygon_index_one_based'] for x in alternate if x['exceeds_face_area_tolerance']],
        worst_face_by_absolute_delta=max(alternate,key=lambda x:x['absolute_area_delta']) if alternate else None)
    return result


def self_checks():
    """Execute four independent synthetic controls; never export their points."""
    square = [[0., 0., 0.], [1., 0., 0.], [1., 1., 0.], [0., 1., 0.]]
    planar = polygon_metrics(square, [1, 2, 3, 4])
    crossed = polygon_metrics(square, [1, 3, 2, 4])
    concave = polygon_metrics(
        [[0., 0., 0.], [1., 0., 0.], [.25, .25, 0.], [0., 1., 0.]],
        [1, 2, 3, 4],
    )
    nonplanar = polygon_metrics(
        [[0., 0., 0.], [1., 0., 0.], [1., 1., .2], [0., 1., 0.]],
        [1, 2, 3, 4],
    )
    controls = {
        "planar_convex_quad": (
            not planar["nonplanar"] and not planar["concave"]
            and planar["proper_crossing"] == 0
            and planar["degenerate_fan_triangles"] == 0
        ),
        "crossed_quad": crossed["proper_crossing"] == 1,
        "concave_quad": concave["concave"] and concave["proper_crossing"] == 0,
        "nonplanar_quad": nonplanar["nonplanar"],
    }
    failed = [name for name, passed in controls.items() if not passed]
    if failed:
        raise AssertionError("Polygon audit self-checks failed: " + ", ".join(failed))
    return {"passed": True, "case_count": len(controls), "controls": controls}


def audit_reference(reference_path):
    """Return the unchanged scalar audit methods plus portable provenance."""
    checks = self_checks()
    reference_path = Path(reference_path)
    before = reference_path.read_bytes()
    reference = tomllib.loads(before.decode())
    assets = {asset["name"]: asset for asset in reference["assets"]}
    result = dict(
        schema_version=1,
        reference=reference_path.name,
        reference_sha256=hashlib.sha256(before).hexdigest(),
        audit_tool_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        self_checks=checks,
        method="Pure-Python covariance Jacobi eigenvectors give best-fit plane; projected signed turns and nonadjacent segment relations; authored-index fan analyzed without coordinate changes or triangle flips.",
        tolerances=dict(
            float32_epsilon=EPS32,
            length_floor=FLOOR,
            length_rule="max(1e-12,8*eps(Float32)*max(face_bbox_diagonal,max_abs_coordinate))",
            area_rule="length_tolerance*max(face_bbox_diagonal,length_tolerance)",
        ),
        interpretation="This evaluates validity of an explicit observer fan. It is not evidence of native GPU triangulation or equality of arbitrary nonplanar polygon surfaces. Native stored normals are independent forward-transformed shading data, not geometric face normals.",
        assets=[aggregate(
            asset["name"], asset["reference_vertices"], asset["native_polygons"],
            "normalized_symbol_coordinate",
        ) for asset in reference["assets"]],
        cases=[aggregate(
            case["name"], case["vertices"],
            assets[case["asset_name"]]["native_polygons"], "m", case["scope"],
        ) for case in reference["cases"]],
    )
    result["reference_bytes_unchanged"] = reference_path.read_bytes() == before
    if not result["reference_bytes_unchanged"]:
        raise RuntimeError("The reference changed during the polygon audit")
    return result


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", type=Path, required=True,
                        help="Native symbol reference TOML to inspect without mutation")
    parser.add_argument("--output", type=Path, required=True,
                        help="Destination JSON containing scalar diagnostics only")
    args = parser.parse_args(argv)
    if args.reference.resolve() == args.output.resolve():
        parser.error("--output must differ from --reference")
    result = audit_reference(args.reference)
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps({
        "assets": len(result["assets"]),
        "cases": len(result["cases"]),
        "self_checks_passed": result["self_checks"]["case_count"],
        "reference_sha256": result["reference_sha256"],
        "audit_tool_sha256": result["audit_tool_sha256"],
    }, sort_keys=True))


if __name__ == "__main__":
    main()
