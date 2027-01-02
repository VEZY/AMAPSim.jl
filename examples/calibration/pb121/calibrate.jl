# Run from the package as described in examples/profiles/README.md.
using AMAPSim, CairoMakie, Statistics, Printf
include(joinpath(pkgdir(AMAPSim),"skills","amapsim-calibration","scripts","dossier.jl"))
include("fit.jl")

function prepare(dest)
    CalibrationDossier.init(joinpath(pkgdir(AMAPSim),"examples","profiles","pb121.toml"),dest)
    for f in ("fit.jl","calibrate.jl","data/traits.csv","decisions.toml")
        cp(joinpath(@__DIR__,f),joinpath(dest,f);force=f=="decisions.toml")
    end
    return dest
end

function savecsv(file, rows)
    open(file,"w") do io
        println(io,join(keys(first(rows)),','))
        for r in rows
            println(io,join(values(r),','))
        end
    end
end

function plotfit(dir,r)
    f = Figure(size=(1030,485),fontsize=15,backgroundcolor="#fbfaf5")
    green, red = "#146455", "#aa472a"
    Label(f[1,1:2],"PB121    /    A constraint on one frond",fontsize=24,font=:bold,halign=:left)
    ax = Axis(f[2,1], xlabel="Leaflet outline exponent",ylabel="Mean area per frond (m²)",
        title="Fit on K2Cl2, ranks 10–17")
    rows = sort(r.trace;by=x->x.exponent)
    lines!(ax,[a.exponent for a in rows],[a.mean_m2 for a in rows],color=green)
    scatter!(ax,[a.exponent for a in rows],[a.mean_m2 for a in rows],color=green,markersize=7,label="Triangle area")
    hlines!(ax,[r.ref.frond_area_m2],linestyle=:dash,color=red,label="Published estimate")
    scatter!(ax,[r.x],[mean(a->a.area,r.fitted)],color=red,markersize=14)
    axislegend(ax;position=:rb,framevisible=false,labelsize=12)
    bx = Axis(f[2,2],xticks=(1:3,[q.treatment for q in r.controls]),ylabel="Mean area per frond (m²)",
        title="Other treatments, aggregate rule")
    for (i,t) in enumerate(r.controls)
        lines!(bx,[i,i],[t.observed,t.predicted],color=:gray)
    end
    scatter!(bx,1:3,[t.observed for t in r.controls],color=red,markersize=14,label="Published")
    scatter!(bx,1:3,[t.predicted for t in r.controls],color=green,marker=:rect,markersize=12,label="Conditional")
    xlims!(bx,0.5,3.5)
    ylims!(bx,5.25,6.32)
    axislegend(bx;position=:lt,framevisible=false,labelsize=12,orientation=:horizontal)
    Label(f[3,1:2],"Five trees per treatment. The second test supplies leaflet count and largest leaflet area from each group.",
          fontsize=14,halign=:left)
    save(joinpath(dir,"figures","fit.png"),f;px_per_unit=1.5)
end

function run(dir)
    r = PB121.fit(dir)
    results = joinpath(dir,"results")
    savecsv(joinpath(results,"fit.csv"),r.trace)
    savecsv(joinpath(results,"checks.csv"),r.controls)
    plotfit(dir,r)
    cp(joinpath(dir,"coconut.fpa"),joinpath(results,"coconut.fpa");force=true)
    profile = with_parameter(r.profile,"organs.Leaf.shape.leaflet_exponent",r.x;
        origin="fitted",source="Mialet-Serra & Bonneau (2004), K2Cl2. See fit.jl and results/fit.csv")
    write_profile(joinpath(results,"pb121.toml"),profile;overwrite=true)
    fmt(x) = @sprintf("%.5f",x)
    area(x) = fmt(mean(v->v.area,x))
    open(joinpath(dir,"report.md"),"w") do io
        println(io,"""# How well does the PB121 coconut reproduce a frond?

**One adult crown, one fitted outline.** In this example AMAPSim emits 98 leaves at stage 10 (seed 2026).
The profile retains 19. The fitted target is the mean single-face leaflet area per frond at ranks 10–17
from the youngest open leaf. The FPA describes a demonstration schedule.

![Area fit and conditional check](figures/fit.png)

## From field estimates to geometry

[Mialet-Serra and Bonneau (2004), tables 5, 6 and 8](https://doi.org/10.37833/cord.v20i02.387)
report means for five trees per treatment in Sumatra. The [table](data/traits.csv) holds the transcribed
aggregates. The reference is July 1995 after drought. Green frond counts from 1996 are not pooled.
[Dauzat and Eroy (1997), sections 2.2–2.3](https://amapstudio.cirad.fr/_media/dauzat_eroy_1997_light_coconut_eja.pdf#page=4)
inspire the relative size profile. The end ratio of 0.374006 is already fixed in the renderer from these area constraints.

A bisection over exponents from 1 to 3 fits the actual sum of triangle areas, in metres, with balanced
bending. Coordinates and rank labels come from the simulated fronds. The baseline gives **$(area(r.base)) m²**.
The candidate exponent **$(fmt(r.x))** gives $(area(r.fitted)) m² against the $(r.ref.frond_area_m2) m² target.
The mean largest leaflet is $(fmt(mean(v->v.largest,r.fitted))) m² versus $(r.ref.largest_area_m2) m² in the table.
These are in-sample constraints on shape.

**Resolution check.** Changing only the leaflet discretisation from 7 to 14 segments gives
$(area(r.refined)) m² per frond. Record this choice with the result. Inspect the base and tips for ground
penetration before treating the model as a physical scene.

## Conditional transfer

For each other treatment, multiply its known leaflet count by its known largest-leaflet area
and by the K2Cl2 ratio of frond area to the product of those two inputs. The [errors](results/checks.csv)
are $(join([string(round(t.relative_percent;digits=1),"%") for t in r.controls],", ")) in table order.
This checks an aggregate rule within one experiment. It does not evaluate mesh accuracy on new trees,
nutrient responses, organ emergence or a growth trajectory.

## Reproduce

Run `julia --project=PROJECT calibrate.jl` inside this generated folder with this AMAPSim checkout,
PlantGeom with bend_axis and CairoMakie. Read [fit.jl](fit.jl) and the [fit trace](results/fit.csv).
The candidate [profile](results/pb121.toml) and FPA are separate from the reference.
""")
        CalibrationDossier.appendix(io,dir)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    if length(ARGS)==1
        run(prepare(abspath(only(ARGS))))
    elseif isempty(ARGS) && isfile(joinpath(@__DIR__,"pb121.toml"))
        run(@__DIR__)
    else
        error("Supply an unused destination directory for the PB121 dossier.")
    end
end
