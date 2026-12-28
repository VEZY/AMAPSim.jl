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
    shift_per_cm::NTuple{2,Float64}
    added::BitVector
    mask::BitMatrix
    scratch::BitMatrix
end

"""
    stand(n; rows, density_m2, spacing_cm, ppcm=4, seed=1,
          zenith_deg=0., azimuth_deg=0.)

Allocate one periodic plot for n individuals, with equal numbers per row.
The first dimension runs along rows. Plant i has a seeded, randomly permuted
planting position and a uniform rotation around its local vertical axis.
The requested physical dimensions are exact. Pixel counts are rounded.
Recreate the stand with the same seed and plant order for each observation.
Parallel rays point towards the plot. The observer is at zenith angle
0 ≤ θ < 90° from vertical and azimuth α from +X (along rows) toward +Y.
Each height z shifts the projected ground point by -z tan(θ) (cos(α), sin(α)).
"""
function stand(n::Integer; rows::Integer, density_m2::Real,
               spacing_cm::Real, ppcm::Real=4, seed::Integer=1,
               zenith_deg::Real=0., azimuth_deg::Real=0.)
    n > 0 && rows > 0 && n % rows == 0 ||
        throw(ArgumentError("Use a positive whole number of plants per row"))
    density, spacing, scale = Float64.((density_m2, spacing_cm, ppcm))
    all(x -> isfinite(x) && x > 0, (density,spacing,scale)) ||
        throw(ArgumentError("Require finite, positive density, row spacing and pixels/cm"))
    θ, α = Float64(zenith_deg), Float64(azimuth_deg)
    0 <= θ < 90 && isfinite(α) ||
        throw(ArgumentError("Require a zenith angle in [0,90) and a finite observer azimuth in degrees"))
    shift = -tand(θ) .* (cosd(α), sind(α))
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
    Stand(size_cm, positions, angles, shift, falses(n), falses(dims), falses(dims))
end

# Translate the entire triangle once for each cell it reaches. Wrapping
# vertices individually would stretch a short leaf across the whole plot.
function periodic_triangle!(mask, a, b, c)
    nx,ny = size(mask)
    xmin,xmax = ceil(Int,min(a[1],b[1],c[1])),floor(Int,max(a[1],b[1],c[1]))
    ymin,ymax = ceil(Int,min(a[2],b[2],c[2])),floor(Int,max(a[2],b[2],c[2]))
    (xmin>xmax || ymin>ymax) && return
    ix = fld(xmin-1,nx):fld(xmax-1,nx)
    iy = fld(ymin-1,ny):fld(ymax-1,ny)
    # A nearly horizontal view can require trillions of periodic copies.
    # Fail before painting this triangle. The caller only commits complete plants.
    length(ix) <= div(100_000,length(iy)) ||
        throw(ArgumentError("A projected triangle spans over 100,000 plot copies. Check zenith, units and plot size"))
    for j in iy, i in ix
        offset = (i*nx, j*ny)
        CalibrationSilhouette.paint!(mask, a .- offset, b .- offset, c .- offset)
    end
end

function paint_mesh!(mask, mesh, location, rotation, scales, shift)
    x,y = location
    s,c = rotation
    kx,ky = scales
    vertical = iszero(shift[1]) && iszero(shift[2])
    xy = map(GB.coordinates(mesh)) do p
        all(isfinite,p) || throw(ArgumentError("Nonfinite mesh position"))
        # Rotate into plot coordinates before projecting along the viewing direction.
        u,v = x+c*p[1]-s*p[2], y+s*p[1]+c*p[2]
        if !vertical
            length(p)==3 || throw(ArgumentError("An oblique view needs 3D coordinates"))
            u += p[3]*shift[1]
            v += p[3]*shift[2]
        end
        # Pixel i samples the centre of physical bin i, including at the seam.
        (0.5+kx*u, 0.5+ky*v)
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
        paint_mesh!(plot.scratch,mesh,location,rotation,scales,plot.shift_per_cm)
    end
    plot.mask .|= plot.scratch
    plot.added[i] = true
    plot
end

"""
    add!(plot, i, scene)

Include the aerial organ geometry of individual i in the projected union.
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
