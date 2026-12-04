const DEMO_SYMBOLS = Dict(
    "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56" => :rauh,
    "c372abd7775c0cf6471e4c83b4b3a174faee3d6ccd896d471109107f1c67f754" => :rauh,
    "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a" => :merisier,
    "052ed21866f4ee31e3126cf26c2db99d8d0d87fd75e9a190d14c9f05bf3591ce" => :merisier,
)

# Transverse spans (max(y) - min(y)) of feulit2 and feumeri in the original
# Rauh and Merisier symbol libraries. Stage-specific symbols can differ.
demo_lamina_width(profile) = profile === :rauh ? 0.30 : 0.378184

function demo_leaf_widths(profile)
    profile === :rauh && return ((6, demo_lamina_width(profile)),)
    profile === :merisier && return ((2, demo_lamina_width(profile)), (3, demo_lamina_width(profile)), (4, 0.28408))
    return ()
end

# An AMAPsim header contains the three OPF libraries without topology or root.
function read_fpa_shapes(header)
    mktemp() do file, io
        write(io, "<opf version=\"2.0\">\n", header,
            "\n<topology class=\"Scene\" scale=\"0\" id=\"1\"/></opf>")
        close(io)
        PlantGeom.read_opf(file; coordinate_scale=1.0)[:ref_meshes]
    end
end
