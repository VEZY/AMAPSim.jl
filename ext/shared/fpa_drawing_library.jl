const DEMO_SYMBOLS = AMAPSim._DRAWING_PROFILES
demo_lamina_width(profile) = AMAPSim._drawing_width(profile)

# An AMAPsim header contains the three OPF libraries without topology or root.
function read_fpa_shapes(header)
    mktemp() do file, io
        write(io, "<opf version=\"2.0\">\n", header,
            "\n<topology class=\"Scene\" scale=\"0\" id=\"1\"/></opf>")
        close(io)
        PlantGeom.read_opf(file; coordinate_scale=1.0)[:ref_meshes]
    end
end
