// Shared WebGL 2 surface renderer for the gallery and the live field tree.
function createPlantRenderer(gl) {
  const vertex = `#version 300 es
    layout(location=0) in vec3 point;
    layout(location=1) in vec3 base;
    layout(location=2) in vec3 blade;
    layout(location=3) in vec3 pigment;
    uniform vec3 right, up;
    uniform vec4 frame, motion;
    out vec3 view, tint;

    // Bend a straight guide into a circular arc. Rotate each transverse
    // section through the local tangent angle, retaining the original relief.
    vec3 arc(vec3 p, vec3 along, vec3 down, float s, float angle) {
      if (abs(angle) < .0001) return p;
      float c = cos(angle), d = sin(angle);
      vec3 offset = p - s*along;
      vec2 uv = vec2(dot(offset, along), dot(offset, down));
      return offset + along*(s*d/angle + (c-1.)*uv.x - d*uv.y)
                    + down*(s*(1.-c)/angle + d*uv.x + (c-1.)*uv.y);
    }

    void main() {
      float time = motion.z, wind = motion.w;
      vec3 p = point;
      float len = length(blade);
      if (len > .00001) {
        vec3 axis = blade/len;
        float s = clamp(dot(p-base, axis), 0., len);
        vec3 down = abs(axis.z) < .9999 ? normalize(axis*axis.z-vec3(0,0,1))
                                      : vec3(1,0,0);
        float phase = dot(base, vec3(19., 7., -13.));
        float flutter = .26*sin(5.5*time + phase) + .13*sin(8.7*time - phase);
        p = base + arc(p-base, axis, down, s, s/len*(motion.y+wind*flutter));
      }

      // One continuous field carries wood, flowers and leaves together.
      // Height is measured from the fixed base, in units of stem height.
      float h = clamp(p.z, 0., 1.);
      float gust = .16*sin(2.2*time) + .07*sin(3.9*time + .8);
      float sway = motion.x + wind*gust;
      p = arc(p, vec3(0,0,1), vec3(.8,.6,0), h, h*sway);
      p.xy += wind*h*h*.027*vec2(-.6,.8)*sin(2.8*time-3.*h+2.*p.x);
      view = vec3(dot(right,p), dot(up,p), dot(cross(right,up),p));
      gl_Position = vec4((view.xy-frame.xy)*frame.zw, -.45*view.z, 1.);
      tint = pigment * (.91+.14*h);
    }`;
  const fragment = `#version 300 es
    precision highp float;
    in vec3 view, tint;
    out vec4 color;
    void main() {
      vec3 n = normalize(cross(dFdx(view), dFdy(view)));
      float light = abs(dot(n, normalize(vec3(-.43,.68,.59))));
      color = vec4(tint*(.65+.51*light+.19*view.z)+.05*pow(light,8.),1.);
    }`;

  const program = gl.createProgram();
  for (const [type, source] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader));
    gl.attachShader(program, shader);
    gl.deleteShader(shader);
  }
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program));
  gl.useProgram(program);
  gl.enable(gl.DEPTH_TEST);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer());
  for (let i=0; i<4; i++) {
    gl.enableVertexAttribArray(i);
    gl.vertexAttribPointer(i, 3, gl.FLOAT, false, 48, 12*i);
  }
  const uniform = key => gl.getUniformLocation(program, key);
  return {right:uniform("right"), up:uniform("up"), frame:uniform("frame"), motion:uniform("motion")};
}
