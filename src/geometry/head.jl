# A radiate inflorescence anchored to an existing distal internode. The
# receptacle, rays and florets share one source and never schedule events.
function _register_head!(r)
    count(label, n) = ModelParameterSpec(Int; unit="count", minimum=1, maximum=n,
        description=label)
    measure(label, unit="cm"; minimum=nextfloat(0.), maximum=nothing) =
        ModelParameterSpec(Float64; unit, minimum, maximum, description=label)
    _profile_model!(r, "AMAPSim.RadiateHead@1", ProfileModel{:head,:radiate}, (
        terminal_rank=count("Final main-axis internode carrying the head", 10_000),
        head_delay=measure("Delay from emission to visible bud", "development_time"; minimum=0.),
        head_duration=measure("Time from bud to full expansion", "development_time"),
        disc_diameter_cm=measure("Mature diameter of the central disc, excluding rays"),
        neck_length_cm=measure("Curved stalk above the final node"),
        ray_length_cm=measure("Exposed length of a marginal ray"),
        ray_width_cm=measure("Maximum width of a marginal ray"),
        ray_count=count("Number of ligulate rays", 512),
        floret_count=count("Disc surface sampling count", 5000),
        head_azimuth_deg=measure("World azimuth of the head normal","deg"; minimum=-360.,maximum=360.),
        head_tilt_deg=measure("Mature inclination of the normal from vertical","deg";minimum=0.,maximum=180.),
    ))
end

function _check_head(models)
    haskey(models, :cluster) && throw(ArgumentError(
        "Choose a terminal head or a cluster on a broadleaf profile"))
    models.head.ray_width_cm <= models.head.disc_diameter_cm ||
        throw(ArgumentError("A ray is wider than its disc"))
end

# Reorient independent laminae in the plane normal to the capitulum.
function _whorl!(mesh, center, x, y, z, radius, length_cm, width, n, opening, phase)
    for i in 1:n
        a = 2π*i/n + 0.024sin(i*4.77) + phase
        radial = cos(a)*x + sin(a)*y
        side = -sin(a)*x + cos(a)*y
        base = center + radius*radial
        start = length(mesh.points) + 1
        DG.blade!(mesh, DG.V(0,0,0), 0., opening + 0.16sin(9.2i),
            length_cm*(1+0.12sin(8.7i)),width; form=:point,
            drop=0.37+0.13cos(i), sweep=0.08sin(i), roll=0.32sin(2.1i),
            wave=0.075, phase=a, camber=0.16, steps=9, across=2)
        for j in start:length(mesh.points)
            q = mesh.points[j]
            mesh.points[j] = DG.Point(base + q[1]*radial + q[2]*side + q[3]*z)
        end
    end
    return mesh
end

function _terminal_head!(rows, by_id, plant)
    h = plant.profile.models.head
    any(r -> r.organ_symbol === :Internode && r.axis_internode_index > h.terminal_rank &&
             by_id[r.organ_id][:PhysiologicalAge] == 1, rows) &&
        throw(ArgumentError("Main shoot extends past the declared terminal rank"))
    # Search by structural rank. The current apex of a juvenile shoot cannot
    # temporarily substitute for the terminal bearer.
    for r in rows
        r.organ_symbol === :Internode && r.axis_internode_index == h.terminal_rank || continue
        bearer = by_id[r.organ_id]
        bearer[:PhysiologicalAge] == 1 || continue
        elapsed = DG.time(plant) - bearer[:EmissionTime] - h.head_delay
        elapsed > 0 || continue
        g = clamp(elapsed/h.head_duration, 0., 1.)
        k = DG.smooth(g)
        k > 1e-5 || continue
        x = DG.radial(deg2rad(h.head_azimuth_deg))
        y = LinearAlgebra.cross(DG.UP, x)
        tilt = deg2rad(h.head_tilt_deg) * DG.smooth(g/0.85)
        normal(a) = cos(a)*DG.UP + sin(a)*x
        z = normal(tilt)
        u = LinearAlgebra.cross(y,z)
        path = DG.V[bearer[:VisualTip]]
        for j in 1:15
            push!(path,last(path) + (h.neck_length_cm*k/15)*normal(tilt*((j-0.5)/15)^2))
        end
        stalk = DG.Mesh()
        r0 = bearer[:VisualDiameterCm]/2
        DG.tube!(stalk,path,range(r0,0.65r0;length=16);sides=10)
        DG.part!(bearer,:Peduncle,stalk,:twig)
        rad = h.disc_diameter_cm*k/2
        c = last(path)+0.16rad*z
        backing = DG.Mesh()
        DG.ellipsoid!(backing,c,z,0.38rad,rad;sides=48,rings=12)
        head = DG.part!(bearer,:Capitulum,backing,:old)
        head[:VisualBase],head[:VisualTip] = last(path),c+0.19rad*z
        head[:DiscDiameterCm],head[:Expansion] = 2rad,k
        src = node_id(bearer)
        bracts = DG.Mesh()
        _whorl!(bracts,c-0.08rad*z,u,y,z,0.69rad,0.58rad,0.28rad,24,-0.16+1.15*(1-k),0.)
        DG.part!(head,:Involucre,bracts,:blade;source=src)
        f = DG.smooth((g-0.37)/0.58)
        if f>0.001
            rays = DG.Mesh()
            _whorl!(rays,c+0.035rad*z,u,y,z,0.91rad,(h.ray_length_cm+0.05h.disc_diameter_cm)*f,
                h.ray_width_cm*sqrt(f),h.ray_count,1.32*(1-f)+0.11,0.13)
            DG.part!(head,:RayFloret,rays,:ray;source=src)
        end
        disc,florets,pollen = DG.Mesh(),DG.Mesh(),DG.Mesh()
        DG.ellipsoid!(disc,c+0.10rad*z,z,0.29rad,0.96rad;sides=48,rings=12)
        DG.part!(head,:Disc,disc,:floret;source=src)
        for i in 1:h.floret_count
            t = sqrt((i-0.5)/h.floret_count)
            a = i*π*(3-sqrt(5.))
            p = c + 0.95rad*t*(cos(a)*u+sin(a)*y) + (0.10+0.15sqrt(1-t^2))*rad*z
            m = t>1-0.24f ? pollen : florets
            DG.ellipsoid!(m,p,z,0.085rad,0.81rad/sqrt(h.floret_count);sides=5,rings=3)
        end
        DG.part!(head,:DiscFloret,florets,:floret;source=src)
        DG.part!(head,:Pollen,pollen,:pollen;source=src)
    end
    return nothing
end
