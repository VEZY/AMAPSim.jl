include(joinpath(@__DIR__, "viewer.jl"))
using .AMAPSimGrowthViewer

# In Kaimon, run this include with mt=true (OpenGL needs the main thread).
viewer = create_viewer()
if abspath(PROGRAM_FILE) == @__FILE__
    wait(viewer.task)
end
