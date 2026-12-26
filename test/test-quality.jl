@testitem "Package quality checks" begin
    using AMAPSim.Modeling
    using Aqua
    using SHA
    using TOML

    Aqua.test_all(
        AMAPSim;
        stale_deps=(;
            ignore=[
                :TOML,
                :Tables,
            ],
        ),
    )

    project = TOML.parsefile(joinpath(pkgdir(AMAPSim), "Project.toml"))
    citation = read(joinpath(pkgdir(AMAPSim), "CITATION.cff"), String)
    citation_version = match(r"(?m)^version:\s*([^\s]+)\s*$", citation)

    @test citation_version !== nothing
    if citation_version !== nothing
        @test only(citation_version.captures) == project["version"]
    end
    @test occursin(r"(?m)^license:\s+MIT\s*$", citation)
    @test occursin(
        r"(?m)^repository-code:\s+https://github\.com/VEZY/AMAPSim\.jl\s*$",
        citation,
    )
    @test occursin(r"(?m)^url:\s+https://github\.com/VEZY/AMAPSim\.jl\s*$", citation)
    @test occursin(r"(?m)^\s+doi:\s+10\.1093/aob/mcm194\s*$", citation)
    @test occursin(r"(?m)^\s+journal:\s+Annals of Botany\s*$", citation)
    @test occursin(r"(?m)^\s+year:\s+2008\s*$", citation)
    @test occursin(r"(?m)^\s+volume:\s+101\s*$", citation)
    @test occursin(r"(?m)^\s+issue:\s+8\s*$", citation)
    @test occursin(r"(?m)^\s+start:\s+1125\s*$", citation)
    @test occursin(r"(?m)^\s+end:\s+1138\s*$", citation)
    @test all(
        name -> occursin("family-names: $name", citation),
        ("Barczi", "Rey", "Caraglio", "de Reffye", "Barthélémy", "Dong", "Fourcaud"),
    )
    @test !occursin("cff-initializer", lowercase(citation))

    benchmark_project = TOML.parsefile(
        joinpath(pkgdir(AMAPSim), "benchmark", "Project.toml"),
    )
    app_project = TOML.parsefile(joinpath(pkgdir(AMAPSim), "app", "Project.toml"))
    docs_project = TOML.parsefile(joinpath(pkgdir(AMAPSim), "docs", "Project.toml"))
    extension_project = TOML.parsefile(joinpath(pkgdir(AMAPSim), "test", "extensions", "Project.toml"))
    # Standalone projects resolve the registered engine independently.
    for environment in (project, benchmark_project, docs_project, extension_project)
        @test environment["compat"]["PlantSimEngine"] == project["compat"]["PlantSimEngine"]
        @test !haskey(get(environment, "sources", Dict()), "PlantSimEngine")
    end
    @testset "Light examples use registered dependencies" begin
        examples = joinpath(pkgdir(AMAPSim), "examples")
        packages = ("ArchimedLight", "PlantBiophysics", "PlantSimEngine", "PlantGeom")
        for name in ("yearly_light", "ecophysiology", "interactive_growth")
            example = TOML.parsefile(joinpath(examples, name, "Project.toml"))
            for package in packages
                @test !haskey(example["sources"], package)
            end
        end
        # The viewer ships a manifest, which can retain an override after
        # removing it from the project.
        viewer = TOML.parsefile(joinpath(examples, "interactive_growth", "Manifest.toml"))
        for package in packages
            entry = only(viewer["deps"][package])
            @test haskey(entry, "git-tree-sha1")
            @test !haskey(entry, "path") && !haskey(entry, "repo-url")
        end
    end
    docs_preferences = TOML.parsefile(
        joinpath(pkgdir(AMAPSim), "docs", "LocalPreferences.toml"),
    )
    docs_root = joinpath(pkgdir(AMAPSim), "docs")
    docs_assets = TOML.parsefile(joinpath(docs_root, "assets.toml"))
    include(joinpath(docs_root, "check_static_export.jl"))
    @test docs_assets["schema_version"] == 2
    @test docs_assets["asset_roots"] == ["src/assets", "src/coffee-assets"]
    verified_assets = Base.invokelatest(check_documentation_asset_ledger, docs_root)
    @test verified_assets == length(docs_assets["assets"])
    documentation_asset = only(filter(
        asset -> asset["path"] == "src/assets/amapsim-architecture.svg",
        docs_assets["assets"],
    ))
    @test documentation_asset["path"] == "src/assets/amapsim-architecture.svg"
    @test documentation_asset["license"] == "MIT"
    @test documentation_asset["media_type"] == "image/svg+xml"
    for asset in docs_assets["assets"]
        documentation_asset_path = joinpath(
            pkgdir(AMAPSim),
            "docs",
            asset["path"],
        )
        @test isfile(documentation_asset_path)
        @test bytes2hex(sha256(read(documentation_asset_path))) == asset["sha256"]
        @test !isempty(asset["license"])
        @test !isempty(asset["media_type"])
        @test !isempty(asset["provenance_kind"])
        @test !isempty(asset["publication_status"])
        @test !isempty(asset["provenance"])
        @test !isempty(asset["redistribution"])
    end
    @test "benchmark" in project["workspace"]["projects"]
    @test benchmark_project["deps"]["AMAPSim"] == project["uuid"]
    @test haskey(benchmark_project["deps"], "BenchmarkTools")
    @test benchmark_project["deps"]["MultiScaleTreeGraph"] ==
          project["deps"]["MultiScaleTreeGraph"]
    @test benchmark_project["sources"]["AMAPSim"]["path"] == "."

    @test app_project["deps"]["AMAPSim"] == project["uuid"]
    @test haskey(app_project["deps"], "ArgParse")
    @test app_project["sources"]["AMAPSim"]["path"] == ".."
    @test !haskey(project["deps"], "ArgParse")
    @test !haskey(project["deps"], "PlantMeteo")

    @test docs_project["compat"]["Bonito"] == "5"
    @test docs_project["compat"]["WGLMakie"] == "0.13"
    @test haskey(docs_project["deps"], "Bonito")
    @test haskey(docs_project["deps"], "WGLMakie")
    @test docs_preferences["Bonito"]["precompile_workload"] === false
    @test docs_preferences["WGLMakie"]["precompile_workload"] === false
    @test !haskey(project["deps"], "Bonito")
    @test !haskey(project["deps"], "WGLMakie")
    @test project["weakdeps"]["Bonito"] == docs_project["deps"]["Bonito"]
    @test project["extensions"]["AMAPSimBonitoExt"] == "Bonito"
    @test project["compat"]["Bonito"] == "5"
    @test !haskey(get(project, "weakdeps", Dict{String,Any}()), "WGLMakie")

    expected_user_api = Set((
        :AMAPSimParameters,
        :AMAPSimTopology,
        :AbstractAxisCategoryInitiationModel,
        :ArchitectureCoordinator,
        :ArchitectureDevelopment,
        :ApicalMeristems,
        :Apply,
        :AxisCategory,
        :AxisInitiationContext,
        :Axes,
        :CategoryInitiationModel,
        :GeneratedPlant,
        :GrowthUnits,
        :GrowthIntent,
        :LegacyParameterError,
        :Leaves,
        :Modeling,
        :ModelParameterSpec,
        :ModelRegistry,
        :Plant,
        :PlantInstance,
        :PlantTemplate,
        :PhysiologicalAgeInitiation,
        :SceneDefinition,
        :SwitchingModel,
        :add_initial_plant!,
        :advance_by!,
        :advance_to!,
        :build_geometry!,
        :build_initial_topology,
        :build_model,
        :compile_plant_template,
        :compile_scene,
        :editor_scene,
        :editor_toml,
        :event_table,
        :generate_plant,
        :geometry_table,
        :growth_intent_key,
        :import_fpa,
        :load_editor_toml!,
        :plantviz,
        :read_parameters,
        :read_reference_axis_project,
        :read_native_scene,
        :read_plant,
        :read_legacy_plant,
        :reference_axis_editor,
        :register_model!,
        :registered_models,
        :replace_model,
        :run_manifest,
        :scene_editor,
        :select_axis_category,
        :select_model_variant,
        :snapshot_table,
        :summary_table,
        :write_native_scene,
        :write_plant,
        :write_run_manifest,
    ))
    exported_user_api = Set(filter(!=(:AMAPSim), names(AMAPSim)))
    exported_modeling_api = Set(filter(!=(:Modeling), names(AMAPSim.Modeling)))

    @test exported_user_api == expected_user_api
    @test length(exported_modeling_api) == 126
    @test isempty(intersect(exported_user_api, exported_modeling_api))
    @test all(exported_modeling_api) do name
        isdefined(AMAPSim, name) &&
            getfield(AMAPSim.Modeling, name) === getfield(AMAPSim, name)
    end
end
