const PSE_QUALIFICATION_REVISION = "ff8b6e5c2d5ad1388f062627aa07a159e48df4c7"
function pse_qualification_root()
    root = realpath(ENV["PSE_JULIAC_ROOT"])
    revision = readchomp(`git -C $root rev-parse HEAD`)
    revision == PSE_QUALIFICATION_REVISION || error("Unexpected PSE qualification revision: $revision")
    success(`git -C $root diff --quiet HEAD -- src Project.toml benchmark/juliac_program/app/src/object_program.jl benchmark/juliac_program/launcher.sh`) ||
        error("Pinned PSE runtime files have local changes")
    return joinpath(root, "benchmark", "juliac_program")
end
