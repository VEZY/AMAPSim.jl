module WorkshopRoleTests
using AMAPSim, PlantSimEngine, Test
using ..HistoricalWorkshopReplay: NativeAMAP
include(joinpath(pkgdir(AMAPSim), "dev", "native", "pse.jl"))

@process "workshop_leaf_observation" verbose=false
struct ObserveLeaf <: AbstractWorkshop_Leaf_ObservationModel end
PlantSimEngine.inputs_(::ObserveLeaf) = (organ_length=Required(Real),)
PlantSimEngine.outputs_(::ObserveLeaf) = (observed_length=0.0,)
function PlantSimEngine.run!(::ObserveLeaf, status, env, constants, context)
    status.observed_length = status.organ_length
    return nothing
end

@testset "Workshop project passes declared roles to a leaf-scale application" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    draft = ext.AxisDraft(read(path), basename(path))
    @test isempty(read_reference_axis_project(IOBuffer(ext._axis_project(draft))).product_symbols)
    edited = ext._axis_set_role(draft, 2, :Leaf)
    named = ext._axis_set_label(edited, 1, "Axe initial")
    @test isempty(draft.product_symbols)
    @test named.bytes == draft.bytes
    @test ext._lateral_duplicate(named, 2, "Feuilles tardives").product_symbols == Dict(2=>:Leaf, 3=>:Leaf)
    @test isempty(ext._axis_set_role(named, 2, nothing).product_symbols)
    @test_throws ArgumentError ext._axis_set_role(named, 3, :Leaf)
    @test_throws ArgumentError ext._axis_set_role(named, 2, :Axis)
    toml = ext._axis_project(named)
    recovered = ext._axis_read_project(toml)
    @test recovered.product_symbols == Dict(2=>:Leaf)
    @test ext._axis_project(recovered) == toml
    @test_throws ArgumentError read_reference_axis_project(IOBuffer(replace(toml, "\"Leaf\"" => "\"GrowthUnit\"")))
    mktemp() do file, io
        write(io,toml)
        close(io)
        project = read_reference_axis_project(file)
        @test project.age_labels == Dict(1=>"Axe initial")
        plant = NativeAMAPPSE.NativePlant(:merisier, project.parameters; seed=1, project.product_symbols)
        observer = ModelSpec(ObserveLeaf(); name=:dimensions, on=Many(scale=:Leaf))
        model = NativeAMAPPSE.scenario((plant,); applications=(observer,), properties=(organ_length=:length,))
        PlantSimEngine.run!(model; steps=2, outputs=:none)
        leaves = model_objects(model; scale=:Leaf)
        @test length(leaves) == 25
        @test any(obj -> model_status(model, obj).observed_length > 0, leaves)
    end
end
end
