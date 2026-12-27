import EzXML
import SHA
import ZipArchives

# SHA-256 of the sorted, concatenated binary digests of the ten source OPFs.
# Repacking the ZIP or including other harvests does not change this fingerprint.
const S3_SHA256 = "92d4948aeb3de1442ed88e897943b8a17a69224775e7712a84fa67b517fd3945"

function _s3_opfs(source)
    archive = ZipArchives.ZipReader(read(source))
    members = filter(ZipArchives.zip_names(archive)) do path
        startswith(basename(path), "P3_Ru_i_") && endswith(path, ".opf")
    end
    sort!(members; by=basename)
    length(members) == length(unique(basename, members)) == 10 ||
        error("Expected ten distinct irrigated Rubi S3 OPFs (P3_Ru_i_*.opf)")
    trees = [splitext(basename(path))[1] => ZipArchives.zip_readentry(archive, path)
             for path in members]
    digests = sort!([SHA.sha256(data) for (_, data) in trees])
    bytes2hex(SHA.sha256(reduce(vcat, digests))) == S3_SHA256 ||
        error("The OPFs differ from the ten original Rubi S3 files")
    return trees
end

_opf_text(node, path) = EzXML.nodecontent(only(findall(path, node)))
_opf_number(node, path) = parse(Float64, _opf_text(node, path))

# A branch base supports every leaf on that axis and all daughter shoots.
function _supported_m2(axis)
    leaves = findall(".//*[@class='Leaf']/Area", axis)
    return sum(x -> parse(Float64, EzXML.nodecontent(x)), leaves) / 10_000
end

function _leaf_pair(node)
    leaves = findall("./*[@class='Leaf']", node)
    length(leaves) == 2 || error("Expected two leaf positions per Rubi S3 metamer")
    areas = map(leaves) do leaf
        area = _opf_number(leaf, "Area")
        blade = _opf_number(leaf, "Length")
        isfinite(area) && isfinite(blade) && area >= 0 && blade >= 0 && (area > 0) == (blade > 0) ||
            error("Inconsistent Rubi S3 leaf length and area")
        return area
    end
    return count(>(0), areas), sum(areas)
end

# The original tables have CRLF line endings and no quoted fields.
function _write_field_table(path, rows; delimiter=',')
    open(path, "w") do io
        join(io, keys(first(rows)), delimiter)
        write(io, "\r\n")
        for row in rows
            join(io, row, delimiter)
            write(io, "\r\n")
        end
    end
end

"""Rebuild the four Rubi S3 calibration tables in dir from a local OPF ZIP."""
function extract_fields(source, dir)
    axes, stems, sites, inventory = NamedTuple[], NamedTuple[], NamedTuple[], NamedTuple[]
    for (tree, data) in _s3_opfs(source)
        topology = only(findall("/opf/topology", EzXML.parsexml(data)))
        _opf_text(topology, "File") == tree || error("Unexpected tree identifier in $tree")
        pairs = positive = 0
        for axis in findall(".//*[@class='Axis']", topology)
            name = _opf_text(axis, "Name")
            order = name == "trunk" ? 0 : 1 + count(==('-'), name)
            identifier = name * "_" * axis["id"]
            nodes = findall("./*[@class='Metamer']", axis)
            size = length(nodes)
            # Width is in cm. A 9 mm lateral base is a likely placeholder.
            base = round(10 * _opf_number(first(nodes), "Width"); digits=8)
            status = order > 0 && base == 9 ? "par_defaut_probable" : "retenu"
            # The reference CSV pads single-digit negative exponents.
            area = string(round(_supported_m2(axis); digits=11))
            push!(axes, (; plante=tree, ordre=order, axe=identifier, metameres=size,
                         base_mm=base, statut=status, surface_m2=replace(area, r"e-(\d)$" => s"e-0\1")))
            for (rank, node) in enumerate(nodes)
                apex = size + 1 - rank
                blades, cm2 = _leaf_pair(node)
                pairs += 1
                positive += blades
                push!(sites, (; tree, axis=identifier, order, size, rank, apex,
                              records=2, positive=blades, area=cm2))
                if order == 0
                    push!(stems, (; stade=3, arbre=tree, rang=rank, rang_depuis_sommet=apex,
                                  longueur_cm=_opf_number(node, "Length"),
                                  largeur_opf_mm=10 * _opf_number(node, "Width"),
                                  d_bas_reconstruit_mm=10 * _opf_number(node, "geometry/dDwn"),
                                  d_haut_reconstruit_mm=10 * _opf_number(node, "geometry/dUp")))
                end
            end
        end
        total = replace(string(round(_supported_m2(topology); digits=8)), '.' => ',')
        push!(inventory, (; id=tree, groupe="P3_Ru_i", noeuds_Leaf=2 * pairs,
                           metameres_avec_deux_Leaf=pairs, feuilles_longueur_positive=positive,
                           surface_brute_m2=total, discordances_presence_longueur_surface=0))
    end
    (length(axes), length(stems), length(sites), sum(r -> r.positive, sites)) == (455, 228, 3190, 5385) ||
        error("Unexpected Rubi S3 axis, stem, metamer or blade count")
    mkpath(dir)
    _write_field_table(joinpath(dir, "axes-s3.csv"), axes)
    _write_field_table(joinpath(dir, "troncs.csv"), stems)
    _write_field_table(joinpath(dir, "sites3.csv"), sites)
    _write_field_table(joinpath(dir, "individus.csv"), inventory; delimiter=';')
    return dir
end
