# Project only the plotted triangles, including any symbol/filter selections.
# A single coverage buffer keeps intersecting triangles from repeatedly darkening
# the floor and bounds the number of extra vertices sent to the browser.
function _shade_triangle!(mask, a, b, c)
    ax, ay = a
    bx, by = b
    cx, cy = c
    area = (bx-ax)*(cy-ay) - (by-ay)*(cx-ax)
    iszero(area) && return
    xlo = max(1, ceil(Int,min(ax,bx,cx)))
    xhi = min(size(mask,1), floor(Int,max(ax,bx,cx)))
    ylo = max(1, ceil(Int,min(ay,by,cy)))
    yhi = min(size(mask,2), floor(Int,max(ay,by,cy)))
    for y in ylo:yhi, x in xlo:xhi
        mask[x,y] && continue
        u = (x-ax)*(cy-ay) - (y-ay)*(cx-ax)
        v = (bx-ax)*(y-ay) - (by-ay)*(x-ax)
        if area > 0 ? (u >= 0 && v >= 0 && u+v <= area) :
                      (u <= 0 && v <= 0 && u+v >= area)
            mask[x,y] = true
        end
    end
end

function _ground_mesh(points, faces, background; n=129)
    isempty(points) && return nothing
    xmin,xmax = extrema(p -> p[1],points)
    ymin,ymax = extrema(p -> p[2],points)
    zmax = maximum(p -> p[3],points)
    span = max(xmax-xmin, ymax-ymin, zmax)
    isfinite(span) && span > 0 || return nothing
    side = 1.8span
    x0 = (xmin+xmax-side)/2 + 0.17max(0.,zmax)
    y0 = (ymin+ymax-side)/2 - 0.12max(0.,zmax)
    # Fixed world-space light from (-0.34, 0.24, 1). The texture remains
    # stationary as the camera rotates, independent of plant units.
    scale = 3(n-1)/side
    projected = map(points) do p
        h = max(0.,p[3])
        (4 + scale*(p[1]-x0+0.34h), 4 + scale*(p[2]-y0-0.24h))
    end
    mask = falses(3n+4,3n+4)
    for f in faces
        i,j,k = f
        max(points[i][3],points[j][3],points[k][3]) < 0 && continue
        _shade_triangle!(mask, projected[i], projected[j], projected[k])
    end

    vertices = Makie.Point3f[]
    triangles = Makie.GLTriangleFace[]
    colors = Makie.RGBf[]
    bg = Makie.RGBf(background)
    floor = Makie.RGBf(0.92,0.90,0.86)
    for j in 1:n, i in 1:n
        u, v = (i-1)/(n-1), (j-1)/(n-1)
        # A small box filter smooths the edge of the projected silhouette.
        covered = count(@view mask[3i-2:3i+4,3j-2:3j+4])/49
        edge = clamp(10min(u,v,1-u,1-v),0.,1.)
        dim = 1-0.28covered
        mix(a,b) = (1-edge)*a + edge*dim*b
        push!(colors, Makie.RGBf(mix(bg.r,floor.r), mix(bg.g,floor.g), mix(bg.b,floor.b)))
        push!(vertices,Makie.Point3f(x0 + side*u,y0 + side*v,0))
        if i>1 && j>1
            k = length(vertices)
            push!(triangles, Makie.GLTriangleFace(k-n-1,k-n,k),
                             Makie.GLTriangleFace(k-n-1,k,k-1))
        end
    end
    return (; vertices, triangles, colors)
end

# Keep the plant's original framing, even when the LScene resets its camera.
# A floor is scenery and contributes no bounds of its own.
Makie.@recipe(ProjectedGround, surface) do _
    Makie.Attributes()
end
Makie.boundingbox(::ProjectedGround, ::Symbol=:data) = Makie.Rect3d()

function Makie.plot!(plot::ProjectedGround)
    floor = plot[:surface][]
    # A tiny offset orders the floor behind the plant in Cairo's painter.
    plane = Makie.mesh!(plot, floor.vertices, floor.triangles;
        color=floor.colors, shading=Makie.NoShading, inspectable=false)
    Makie.translate!(plane, 0, 0, -eps(Float32))
    return plot
end

function _plot_scene(tree; ground, kwargs...)
    result = PlantGeom.plantviz(tree; kwargs...)
    ground || return result
    fig, axis, plot = result
    floor = _ground_mesh(plot[:vertices][], plot[:faces][], fig.scene.backgroundcolor[])
    isnothing(floor) || projectedground!(axis.scene, floor)
    return result
end
