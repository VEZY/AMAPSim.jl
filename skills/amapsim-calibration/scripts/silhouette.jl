module CalibrationSilhouette
using LinearAlgebra
import AMAPSim: PlantGeom
const GB = PlantGeom.GeometryBasics

cross2(a,b,c) = (b[1]-a[1])*(c[2]-a[2])-(b[2]-a[2])*(c[1]-a[1])
function paint!(grid,a,b,c)
    signed = cross2(a,b,c)
    abs(signed)>1e-10 || return
    lo(d) = max(1,ceil(Int,min(a[d],b[d],c[d])))
    hi(d) = min(size(grid,d),floor(Int,max(a[d],b[d],c[d])))
    for j in lo(2):hi(2), i in lo(1):hi(1)
        p = (i,j)
        if cross2(a,b,p)*signed>=0 && cross2(b,c,p)*signed>=0 && cross2(c,a,p)*signed>=0
            grid[i,j] = true
        end
    end
end

"""
    silhouette(meshes; origin, horizontal, vertical, xlim, ylim, pixels_per_unit)

Orthographic union of triangles in world coordinates. Pass GeometryBasics
meshes, e.g. `PlantGeom.refmesh_to_mesh.(parts)`. The first mask dimension
is horizontal. Both directions must be unit vectors and orthogonal.
Bounds are relative to the origin and must contain all vertices with an
empty margin. The returned area is in squared input units.
"""
function silhouette(meshes; origin, horizontal, vertical, xlim, ylim, pixels_per_unit)
    ppu = pixels_per_unit
    isfinite(ppu) && ppu>0 || throw(ArgumentError("Expected positive pixel density"))
    all(v->length(v)==3 && all(isfinite,v),(origin,horizontal,vertical)) &&
        isapprox(norm(horizontal),1.;atol=1e-6) && isapprox(norm(vertical),1.;atol=1e-6) &&
        abs(dot(horizontal,vertical))<1e-6 || throw(ArgumentError("Use an orthonormal image plane"))
    function size_pixels(bounds)
        length(bounds)==2 && all(isfinite,bounds) && bounds[2]>bounds[1] ||
            throw(ArgumentError("Need increasing, finite bounds"))
        ceil(Int,(bounds[2]-bounds[1])*ppu)
    end
    grid = falses(size_pixels(xlim),size_pixels(ylim))
    triangles = 0
    for m in meshes
        xy = map(GB.coordinates(m)) do p
            v = p - origin
            a = (dot(v,horizontal)-first(xlim))*ppu+0.5
            b = (dot(v,vertical)-first(ylim))*ppu+0.5
            1<a<size(grid,1) && 1<b<size(grid,2) ||
                throw(ArgumentError("Clipping or invalid vertex. Check origin, units and margins."))
            (a,b)
        end
        for f in GB.faces(m)
            length(f)==3 || throw(ArgumentError("Expected a triangulated mesh"))
            paint!(grid,xy[f[1]],xy[f[2]],xy[f[3]])
            triangles += 1
        end
    end
    triangles>0 || throw(ArgumentError("No triangles to project"))
    return (; mask=grid, area=count(grid)/ppu^2)
end
end
