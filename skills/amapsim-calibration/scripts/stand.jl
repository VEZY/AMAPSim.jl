module CalibrationStand

using Random: Xoshiro, randperm
import AMAPSim: MultiScaleTreeGraph as MTG, PlantGeom as PG
include("silhouette.jl")
const GB = PG.GeometryBasics
export stand, add!, cover

struct Stand
    size_cm::NTuple{2,Float64}
    positions_cm::Vector{NTuple{2,Float64}}
    azimuths_rad::Vector{Float64}
    added::BitVector
    mask::BitMatrix
    scratch::BitMatrix
end

"""
    stand(n; rows, density_m2, spacing_cm, ppcm=4, seed=1)

Allocate one periodic plot for n individuals, with equal numbers per row.
The first dimension runs along rows. Plant i has a seeded, randomly permuted
planting position and a uniform rotation around its local vertical axis.
The requested physical dimensions are exact. Pixel counts are rounded.
Recreate the stand with the same seed and plant order for each observation.
"""
function stand(n::Integer; rows::Integer, density_m2::Real,
               spacing_cm::Real, ppcm::Real=4, seed::Integer=1)
    n > 0 && rows > 0 && n % rows == 0 ||
        throw(ArgumentError("Use a positive whole number of plants per row"))
    density, spacing, scale = Float64.((density_m2, spacing_cm, ppcm))
    all(x -> isfinite(x) && x > 0, (density,spacing,scale)) ||
        throw(ArgumentError("Require finite, positive density, row spacing and pixels/cm"))
    columns = div(n,rows)
    pitch = 10_000 / (density * spacing)
    size_cm = (columns * pitch, rows * spacing)
    all(x -> 0.5 < x*scale < typemax(Int), size_cm) ||
        throw(ArgumentError("Plot dimensions cannot be rasterised at the requested scale"))
    dims = round.(Int, size_cm .* scale)
    rng = Xoshiro(seed)
    positions = map(randperm(rng,n)) do k
        y,x = divrem(k-1, columns)
        ((x+0.5)*pitch, (y+0.5)*spacing)
    end
    angles = 2π .* rand(rng,n)
    Stand(size_cm, positions, angles, falses(n), falses(dims), falses(dims))
end

# Translate the entire triangle once for each cell it reaches. Wrapping
# vertices individually would stretch a short leaf across the whole plot.
function periodic_triangle!(mask, a, b, c)
    nx,ny = size(mask)
    xmin,xmax = ceil(Int,min(a[1],b[1],c[1])),floor(Int,max(a[1],b[1],c[1]))
    ymin,ymax = ceil(Int,min(a[2],b[2],c[2])),floor(Int,max(a[2],b[2],c[2]))
    (xmin>xmax || ymin>ymax) && return
    for j in fld(ymin-1,ny):fld(ymax-1,ny), i in fld(xmin-1,nx):fld(xmax-1,nx)
        offset = (i*nx, j*ny)
        CalibrationSilhouette.paint!(mask, a .- offset, b .- offset, c .- offset)
    end
end

function paint_mesh!(mask, mesh, location, rotation, scales)
    x,y = location
    s,c = rotation
    kx,ky = scales
    xy = map(GB.coordinates(mesh)) do p
        all(isfinite,p) || throw(ArgumentError("Nonfinite mesh position"))
        # Pixel i samples the centre of physical bin i, including at the seam.
        (0.5+kx*(x+c*p[1]-s*p[2]), 0.5+ky*(y+s*p[1]+c*p[2]))
    end
    for f in GB.faces(mesh)
        length(f)==3 || throw(ArgumentError("Triangulate the organ mesh before projection"))
        periodic_triangle!(mask,xy[f[1]],xy[f[2]],xy[f[3]])
    end
end

function accumulate_plant!(plot, i, meshes)
    plot.added[i] && throw(ArgumentError("Plant $i has already been added to this stand"))
    location = plot.positions_cm[i]
    rotation = sincos(plot.azimuths_rad[i])
    scales = size(plot.mask) ./ plot.size_cm
    # Keep a reusable per-plant buffer so malformed geometry cannot partly
    # modify an existing stand. Memory is independent of the number of dates.
    fill!(plot.scratch,false)
    for mesh in meshes
        paint_mesh!(plot.scratch,mesh,location,rotation,scales)
    end
    plot.mask .|= plot.scratch
    plot.added[i] = true
    plot
end

"""
    add!(plot, i, scene)

Include the aerial organ geometry of individual i in an overhead union.
Supply a single plant rooted at (0,0) in centimetres, with no ground, roots
or studio objects. All supplied meshes, including dry tissue, contribute.
An empty scene represents an individual with no visible organs at this date.
A vector of triangulated GeometryBasics meshes is also accepted.
"""
function add!(plot::Stand, i::Integer, scene)
    meshes = (PG.refmesh_to_mesh(n) for n in MTG.traverse(scene,identity) if PG.has_geometry(n))
    accumulate_plant!(plot,i,meshes)
end
add!(plot::Stand, i::Integer, meshes::AbstractVector) = accumulate_plant!(plot,i,meshes)

"""Fraction of the plot covered by the union of all individual projections added so far."""
cover(plot::Stand) = count(plot.mask) / length(plot.mask)

end
