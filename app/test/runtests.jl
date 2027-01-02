using AMAPSim
using AMAPSimApp
import JSON
using Test

const FIXTURE = joinpath(@__DIR__, "fixtures", "synthetic.fpa")
const PROFILE = joinpath(@__DIR__, "fixtures", "synthetic.toml")

function json_cli(args; status = 0, command = first(args))
    stdout = IOBuffer()
    stderr = IOBuffer()
    @test AMAPSimApp.main(args; stdout, stderr) == status
    @test isempty(take!(status == 0 ? stderr : stdout))
    response = JSON.parse(String(take!(status == 0 ? stdout : stderr)))
    @test response["command"] == command
    @test response["ok"] === (status == 0)
    if status != 0
        diagnostic = response["error"]
        @test diagnostic["code"] == (status == 2 ? "usage_error" : "workflow_error")
        @test !isempty(diagnostic["message"])
        @test !isempty(diagnostic["hint"])
        return diagnostic
    end
    return response["result"]
end

@testset "AMAPSim command-line application" begin
    @testset "help and stable usage errors" begin
        stdout = IOBuffer()
        stderr = IOBuffer()
        @test AMAPSimApp.main(["--help"]; stdout, stderr) == 0
        help = String(take!(stdout))
        @test occursin("usage: amapsim", help)
        @test occursin("legacy developmental horizon", help)
        @test occursin(r"mtg or standalone\s+embedded opf", lowercase(help))
        @test occursin("not calendar time", help)
        @test occursin("linked OPS", help)
        @test occursin("legacy output modules", help)
        @test occursin("compiled plugins", help)
        @test occursin("inspect PROFILE.toml", help)
        @test occursin("models [ORGAN]", help)
        @test !occursin("-cModule", help)
        @test !occursin("LineTree", help)
        @test isempty(String(take!(stderr)))

        @test AMAPSimApp.main(["models", "--help"]; stdout, stderr) == 0
        @test occursin("usage: amapsim models", String(take!(stdout)))
        @test isempty(String(take!(stderr)))

        @test AMAPSimApp.main(String[]; stdout, stderr) == 2
        @test occursin("usage: amapsim", String(take!(stderr)))
        @test AMAPSimApp.main([FIXTURE, "not-an-integer"]; stdout, stderr) == 2
        @test occursin("amapsim:", String(take!(stderr)))
        @test AMAPSimApp.main([FIXTURE, "2", "--format", "csv"]; stdout, stderr) == 2
        @test occursin("amapsim:", String(take!(stderr)))
    end

    @testset "profile and model queries" begin
        @test json_cli(["validate", PROFILE]) === true
        inspected = json_cli(["inspect", PROFILE])
        @test inspected["id"] == "synthetic"
        @test inspected["architecture"]["source"] == "synthetic.fpa"
        @test isempty(inspected["parameters"])
        models = json_cli(["models"])
        leaf_models = json_cli(["models", "Leaf"])
        @test models == AMAPSim.available_models()
        @test leaf_models == AMAPSim.available_models(:Leaf)
        reference = "AMAPSim.PinnateLeaf@1"
        @test reference in leaf_models
        model = json_cli(["describe", reference])
        @test model["reference"] == reference
        @test model["organ"] == "Leaf"
        petiole = only(p for p in model["parameters"] if p["name"] == "petiole_length_m")
        @test petiole["unit"] == "m"
        @test petiole["required"] === true
    end

    @testset "machine-readable diagnostics" begin
        for args in (["inspect"], ["validate"], ["describe"], ["models", "Leaf", "Root"])
            error = json_cli(args; status = 2)
            @test occursin("usage: amapsim $(first(args))", error["hint"])
        end
        error = json_cli(["describe", "unknown.Model@999"]; status = 1)
        @test occursin("amapsim models", error["hint"])
        json_cli(["validate", joinpath(@__DIR__, "missing.toml")]; status = 1)
        json_cli([PROFILE, "bad-stage", "--json"]; status = 2, command = "generate")
        mktempdir() do directory
            bad = joinpath(directory, "café.toml")
            write(bad, "[broken")
            json_cli(["inspect", bad]; status = 1)
            json_cli(["validate", bad]; status = 1)
        end
    end

    @testset "profile generation and JSON paths" begin
        mktempdir() do directory
            output = joinpath(directory, "profile.mtg")
            manifest = joinpath(directory, "profile.toml")
            args = [PROFILE, "2", "--output", output, "--manifest", manifest, "--json"]
            paths = json_cli(args; command = "generate")
            @test paths["plant"] == output
            @test paths["manifest"] == manifest
            @test only(summary_table(read_plant(output))).stage == 2
            @test isfile(manifest)
            error = json_cli(args; status = 1, command = "generate")
            @test occursin("already exists", error["message"])

            opf = joinpath(directory, "profile.opf")
            args = [PROFILE, "2", "--format", "opf", "-o", opf, "--json"]
            paths = json_cli(args; command = "generate")
            @test paths["plant"] == opf
            @test isnothing(paths["manifest"])
            @test only(summary_table(read_plant(opf))).internode_count > 0
        end
    end

    @testset "deterministic MTG generation and manifest" begin
        mktempdir() do directory
            output = joinpath(directory, "plant.mtg")
            manifest = joinpath(directory, "run.toml")
            stdout = IOBuffer()
            stderr = IOBuffer()
            arguments = [
                FIXTURE,
                "2",
                "--seed",
                "7",
                "--format",
                "mtg",
                "--output",
                output,
                "--manifest",
                manifest,
                "--position",
                "1",
                "2",
                "3",
            ]

            @test AMAPSimApp.main(arguments; stdout, stderr) == 0
            @test isempty(String(take!(stderr)))
            success = String(take!(stdout))
            @test occursin("plant: $(abspath(output))", success)
            @test occursin("manifest: $(abspath(manifest))", success)
            @test isfile(output)
            @test isfile(manifest)
            restored = read_plant(output)
            summary = only(summary_table(restored))
            @test summary.stage == 2
            plant = only(row for row in snapshot_table(restored) if row.symbol == :Plant)
            @test (plant.attr_X, plant.attr_Y, plant.attr_Z) == (1.0, 2.0, 3.0)

            @test AMAPSimApp.main(arguments; stdout, stderr) == 1
            @test occursin("already exists", String(take!(stderr)))
            @test AMAPSimApp.main([arguments; "--overwrite"]; stdout, stderr) == 0
            @test isempty(String(take!(stderr)))
        end
    end

    @testset "default naming and OPF workflow" begin
        mktempdir() do directory
            stdout = IOBuffer()
            stderr = IOBuffer()
            cd(directory) do
                @test AMAPSimApp.main([FIXTURE, "2", "--seed", "5"]; stdout, stderr) == 0
            end
            default_output = joinpath(directory, "synthetic_2_5.mtg")
            @test isfile(default_output)
            @test isempty(String(take!(stderr)))

            opf = joinpath(directory, "plant.opf")
            manifest = joinpath(directory, "opf-run.toml")
            @test AMAPSimApp.main(
                [
                    FIXTURE,
                    "2",
                    "--format",
                    "opf",
                    "--output",
                    opf,
                    "--manifest",
                    manifest,
                    "--internode-sides",
                    "6",
                    "--cap-ends",
                ];
                stdout,
                stderr,
            ) == 0
            @test isfile(opf)
            @test isfile(manifest)
            @test only(summary_table(read_plant(opf))).internode_count > 0
            @test isempty(String(take!(stderr)))
        end
    end

    @testset "workflow errors and optional dependency boundary" begin
        stdout = IOBuffer()
        stderr = IOBuffer()
        @test AMAPSimApp.main([joinpath(@__DIR__, "missing.fpa"), "2"]; stdout, stderr) == 1
        @test occursin("does not exist", String(take!(stderr)))
        @test AMAPSimApp.main([FIXTURE, "-1"]; stdout, stderr) == 1
        @test occursin("cannot be negative", String(take!(stderr)))
        @test !any(package_id -> package_id.name == "Makie", keys(Base.loaded_modules))
    end
end
