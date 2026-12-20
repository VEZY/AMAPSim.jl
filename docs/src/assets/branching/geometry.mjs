// Place unit PlantGeom meshes on the existing tree, without running growth.
// All lengths here are cm. Only the final vertex buffer uses plant-height units.
const plus = (a, b) => a.map((v, i) => v + b[i]);
const times = (a, s) => a.map(v => v*s);
const cross = (a, b) => [a[1]*b[2] - a[2]*b[1], a[2]*b[0] - a[0]*b[2], a[0]*b[1] - a[1]*b[0]];
const unit = a => times(a, 1 / Math.hypot(...a));
const up = [0, 0, 1];
const shoot = r => unit(r.tip.map((v, i) => v - r.base[i]));
const tilt = (r, angle) => plus(times(shoot(r), Math.cos(angle)), times(r.radial, Math.sin(angle)));

export function unpack(shapes, names = ["stem", "broadleaf", "lobed", "bud", "berry", "blossom"]) {
  for (const name of names) {
    const mesh = shapes[name];
    if (!mesh.points.length || mesh.points.length % 3 || !mesh.faces.length || mesh.faces.length % 3 ||
        !mesh.points.every(Number.isFinite) ||
        !mesh.faces.every(i => Number.isInteger(i) && i >= 0 && 3*i < mesh.points.length))
      throw Error("Invalid PlantGeom template: " + name);
    mesh.points = Float32Array.from(mesh.points, v => v / 10000);
  }
  return shapes;
}

export function surfaces(plant, shapes, {shape, length, angle}) {
  const stems = [], crown = [];
  function place(group, kind, base, direction, size, bottom, top, color, side) {
    const along = times(direction, size);
    const across = side || unit(cross(Math.abs(direction[2]) < .999 ? up : [1,0,0], direction));
    group.push({mesh: shapes[kind], kind, base, along, across, normal: cross(direction, across),
                bottom, top, color, leaf: kind === shape});
  }
  const sites = new Map(plant.rows.map(r => [r.id + "/" + r.rank, r]));
  for (const r of plant.rows) {
    if (!r.rank) {
      // A dormant axis is a point in the simulation. Give it a bud only.
      const parent = sites.get(r.parent + "/" + r.bearer);
      place(stems, "bud", r.tip, parent ? tilt(parent, .75) : up, .27, .33, .33, [.55,.68,.19]);
      continue;
    }
    const axis = shoot(r);
    const height = Math.hypot(...r.tip.map((v, i) => v - r.base[i]));
    const bark = [[.52,.32,.16], [.49,.39,.17], [.43,.52,.16]][r.order];
    place(stems, "stem", r.base, axis, height, r.bottom, r.top, bark, r.radial);

    // Insertion and divergence are relative to the bent parent frame. Keep
    // the blade's cross section horizontal where gravity gives a direction.
    const direction = tilt(r, angle * Math.PI / 180);
    const side = unit(Math.abs(direction[2]) < .999 ? cross(up, direction) : cross(axis, r.radial));
    const petiole = length * .12;
    const base = plus(r.tip, times(direction, petiole));
    const tone = .5 + .5*Math.sin(13*r.rank + 17*r.id);
    place(crown, "stem", r.tip, direction, petiole, .035, .022, [.4,.54,.15]);
    place(crown, shape, base, direction, length, length*.46, length*.46,
          [.086 + .17*tone, .41 + .18*tone, .235 - .12*tone], side);

    if (r.ornament) {
      const flower = r.ornament === 1;
      const stalk = unit(plus(times(side, .76), times(up, flower ? .65 : -.65)));
      const start = plus(r.tip, times(stalk, .35));
      place(crown, "stem", r.tip, stalk, .35, .033, .02, [.4,.52,.13]);
      if (flower) place(crown, "blossom", start, stalk, .53, .53, .53, [1,.75,.52]);
      else place(crown, "berry", start, stalk, .37, .37, .37, [.92,.18,.08]);
    }
  }

  // Group wood first. The three views share one frame and one set of buffers.
  const height = Math.max(2, ...plant.rows.map(r => Math.hypot(...r.tip)));
  return buffers(stems, crown, height, .14);
}

// Historical drawings already encode their relief. Only the teaching
// blades above add a transverse fold.
export function buffers(stems, crown, height, fold = 0) {
  const parts = stems.concat(crown);
  const vertices = new Float32Array(parts.reduce((n, p) => n + p.mesh.points.length*4, 0));
  const indices = new Uint32Array(parts.reduce((n, p) => n + p.mesh.faces.length, 0));
  let offset = 0, index = 0, wood = 0;
  for (const p of parts) {
    for (const id of p.mesh.faces) indices[index++] = offset/12 + id;
    if (p === stems.at(-1)) wood = index;
    const points = p.mesh.points;
    for (let j = 0; j < points.length; j += 3) {
      const x = points[j], y = points[j+1], z = points[j+2];
      const width = p.bottom + x*(p.top-p.bottom);
      const relief = p.leaf ? fold*Math.abs(y) : 0;
      for (let k=0; k<3; ++k) {
        const pos = p.base[k] + x*p.along[k] + width*(y*p.across[k] + (z+relief)*p.normal[k]);
        vertices[offset+k] = pos/height;
        vertices[offset+3+k] = p.base[k]/height;
        vertices[offset+6+k] = p.leaf ? p.along[k]/height : 0;
        vertices[offset+9+k] = p.color[k] * (p.leaf && y === 0 ? 1.18 : 1);
      }
      offset += 12;
    }
  }
  return {vertices, indices, height, wood};
}
