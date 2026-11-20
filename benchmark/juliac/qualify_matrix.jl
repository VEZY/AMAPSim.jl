using Test
include("downstream_amapsim_build.jl")
include("downstream_amapsim_matrix_checks.jl")

"""Build once with public Compilation.compile and compare all77 maintained states.
The case selector belongs only to the qualification executable.
"""
function qualify_matrix(; destination)
    artifact = build_amapsim(; destination)
    return DownstreamAMAPSimMatrixChecks.check_matrix(artifact.executable;
        destination=joinpath(artifact.directory,"matrix-records"))
end

if abspath(PROGRAM_FILE) == @__FILE__
    length(ARGS) == 1 || error("Pass a new build destination.")
    @testset "AMAP real native five-case matrix" begin
        result = qualify_matrix(; destination=abspath(only(ARGS)))
        @test result.checkpoints == 77
    end
end
