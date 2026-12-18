"""Build the gallery from simulated 3-D organs. Run separately from makedocs."""
module GrowthGallery
using AMAPSim, PlantGeom, MultiScaleTreeGraph, LinearAlgebra
const root = pkgdir(AMAPSim)
include(joinpath(root, "dev/native/native.jl"))
module Coffee
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "examples/coffee/run.jl"))
end

const GB = PlantGeom.GeometryBasics
const V = GB.Vec{3,Float64}
const Triangle = NTuple{3,Int}
struct Organ
    base::V
    tip::V
    bottom::Float64
    top::Float64
    points::Vector{V}
    faces::Vector{Triangle}
    kind::Symbol
end
Organ(a,b,bottom,top) = Organ(a,b,bottom,top,V[],Triangle[],:stem)

function triangles(mesh; reflected=false)
    map(GB.faces(mesh)) do face
        i, j, k = Base.to_index.(face)
        reflected ? (i,k,j) : (i,j,k)
    end
end

function coffee(t)
    iszero(t) && return Organ[]
    # Rebuild from the same seed. Finalizing leaf dimensions is destructive,
    # so a rendered snapshot must never become the next initial state.
    result = generate_plant(Coffee.coffee_parameters();stage=0,seed=2026,outputs=:none)
    advance_to!(result.simulation,t)
    Coffee.finalize_coffee!(result,t)
    Coffee.reconstruct_coffee_geometry!(result;seed=2026)
    organs = Organ[]
    faces = triangles(Coffee.coffee_leaf_prototype().ref_mesh.mesh)
    for r in geometry_table(result)
        a = V(r.base_x,r.base_y,r.base_z)
        b = V(r.tip_x,r.tip_y,r.tip_z)
        if r.organ_kind == :leaf
            g = MultiScaleTreeGraph.get_node(result.topology.scene, r.organ_id)[:geometry]
            pts = V.(GB.coordinates(PlantGeom.geometry_to_mesh(g)))
            push!(organs, Organ(a,b,r.base_width,r.top_width,pts,faces,:leaf))
        else
            push!(organs, Organ(a,b,r.base_width,r.top_width))
        end
    end
    organs
end

# LineTree interchanges the transverse axes of the simulated frame.
# Reverse the winding once per drawing, then share it across all stages.
function drawing_library(profile)
    refs = AMAPSim._drawing_references(profile)
    Dict(id => (kind=symbol.kind, points=GB.coordinates(refs[id].mesh),
                faces=triangles(refs[id].mesh; reflected=true))
         for (id,symbol) in AMAPSim._drawing_symbols(profile))
end

function place_drawing(drawing, a, b, bottom, top, normal, secondary)
    points = map(drawing.points) do (x,y,z)
        diameter = bottom + x * (top-bottom)
        a + x*(b-a) + diameter * (y*normal + z*secondary)
    end
    Organ(a,b,bottom,top,points,drawing.faces,drawing.kind)
end

function historical(path, profile, stages)
    pars = read_parameters(path)
    model = NativeAMAP.NativeModel(pars;seed=1)
    drawings = drawing_library(profile)
    map(stages) do t
        NativeAMAP.advance_to!(model,t)
        p = model.plant
        organs = Organ[]
        for o in p.organs
            axis = p.axes[o.axis]
            o.active && axis.active || continue
            a,b = V(o.base),V(o.tip)
            age = p.growth_units[p.sites[o.site].gu].reference_age
            id = trunc(Int, AMAPSim.valueat(pars.axis.topology.symbol_number,age))
            bottom,top = o.diameter_bottom,o.diameter_top
            if haskey(drawings,id)
                push!(organs,place_drawing(drawings[id],a,b,bottom,top,V(o.frame[3]),V(o.frame[2])))
            else
                push!(organs,Organ(a,b,bottom,top))
            end
        end
        organs
    end
end

# Orthographic software rasterizer. Depth testing keeps overlapping leaves
# correctly ordered even when two blades cross in the projection.
const sizepx = 1440
function triangle!(img,depth,a,b,c,color)
    x,y,z = a
    u,v = b-a,c-a
    det = u[1]*v[2]-u[2]*v[1]
    abs(det) < 1e-8 && return
    for j in max(1,ceil(Int,min(y,b[2],c[2]))):min(sizepx,floor(Int,max(y,b[2],c[2]))),
        i in max(1,ceil(Int,min(x,b[1],c[1]))):min(sizepx,floor(Int,max(x,b[1],c[1])))
        s = ((i-x)*v[2]-(j-y)*v[1])/det
        t = ((j-y)*u[1]-(i-x)*u[2])/det
        min(s,t,1-s-t) >= -1e-7 || continue
        d = z+s*u[3]+t*v[3]
        d > depth[i,j] || continue
        depth[i,j] = d
        for k in 1:3
            img[k,i,j] = round(UInt8,clamp(color[k],0,255))
        end
        img[4,i,j] = 255
    end
end

function render(frames,dir,name;az=0.65,el=0.23)
    right = V(cos(az),sin(az),0)
    look = V(sin(az)*cos(el),-cos(az)*cos(el),sin(el))
    down = cross(right,look)
    project(p) = V(dot(p,right),dot(p,down),dot(p,look))
    lo,hi = V(0,0,0),V(0,0,0)
    for frame in frames, o in frame, p in (isempty(o.points) ? (o.base,o.tip) : o.points)
        q = project(p)
        lo,hi = min.(lo,q),max.(hi,q)
    end
    scale = 0.94sizepx/maximum((hi-lo)[1:2])
    screen(p) = (project(p)-(hi+lo)/2)*scale + V(sizepx/2,sizepx/2,0)
    light = normalize(V(-0.45,-1,0.42))
    for (f,frame) in enumerate(frames)
        img = zeros(UInt8,4,sizepx,sizepx)
        depth = fill(-Inf,sizepx,sizepx)
        for (index,o) in enumerate(frame)
            a,b = screen(o.base),screen(o.tip)
            if o.kind === :stem
                delta = b-a
                norm(delta[1:2]) > 1e-6 || continue
                side = normalize(V(-delta[2],delta[1],0))
                r,s = max(1.25,scale*o.bottom/2),max(1.25,scale*o.top/2)
                for k in 0:7
                    u,v = (k-4)/4,(k-3)/4
                    wood = (0.55+0.55sqrt(1-((u+v)/2)^2))*V(130,92,55)
                    triangle!(img,depth,a+u*r*side,b+u*s*side,b+v*s*side,wood)
                    triangle!(img,depth,a+u*r*side,a+v*r*side,b+v*s*side,wood)
                end
                continue
            end
            points = screen.(o.points)
            tone = 0.5+0.5sin(17.31index)
            pigment = o.kind === :flower ? V(255,249,230) :
                      o.kind === :fruit ? V(190,44,55) :
                      o.kind === :internode ? V(97,140,51) :
                      o.kind === :bud ? V(139,160,63) : V(27+49tone,94+40tone,69-25tone)
            for (i,j,k) in o.faces
                p,q,r = points[i],points[j],points[k]
                n = cross(q-p,r-p)
                norm(n) < 1e-9 && continue
                illumination = abs(dot(normalize(n),light))
                brightness = o.kind === :leaf ? 0.49+0.61illumination+0.19tone+0.35p[3]/sizepx :
                             0.66+0.36illumination
                triangle!(img,depth,p,q,r,pigment*brightness)
            end
        end
        write(joinpath(dir,"$name-$f.rgba"),img)
    end
    length.(frames)
end

function generate(dir)
    mkpath(dir)
    fixture = joinpath(root,"test/fixtures/native_originals")
    for (name,file,last) in ((:merisier,"merisier.fpa",6),(:rauh,"mod_Rauh.fpa",4))
        frames = historical(joinpath(fixture,file),name,range(0,last;length=25))
        counts = render(frames,dir,name;el=0.36)
        @info name counts
    end
    counts = render(coffee.(range(0,3;length=25)),dir,:coffee;az=0.83,el=0.28)
    @info "coffee" counts
end
end
