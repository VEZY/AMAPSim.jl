// A generic twig with scaled buds. The base and all old nodes stay fixed
// while the terminal meristem persists or a lateral takes over.
const green = "#184d41", russet = "#ac512b";

function stem(d, width, relay = false) {
  return `<g fill="none" stroke-linecap="round">
    <path d="${d}" stroke="${relay ? "#773c24" : green}" stroke-width="${width}"/>
    <path d="${d}" stroke="${relay ? "#cf7740" : "#54794b"}" stroke-width="${width * .71}"/>
    <path d="${d}" stroke="${relay ? "#ffba72" : "#a8b76b"}" stroke-width="${width * .17}" transform="translate(-1 0)"/>
  </g>`;
}

// Petiole and blade share a gently arched midrib. Negative scale mirrors a leaf.
function leaf(x, y, scale) {
  return `<g transform="translate(${x} ${y}) scale(${scale} ${Math.abs(scale)})">
    <path d="M22 -11 C41 -40 85 -38 118 -16 Q128 -10 137 -9 C105 -7 64 18 22 -11"
          fill="#64945d" stroke="#35674a" stroke-width="1.25"/>
    <path d="M22 -11 Q59 -29 137 -9 C105 -7 64 18 22 -11" fill="#397650"/>
    <path d="M32 -14 Q37 -21 47 -26 M46 -16 Q54 -25 66 -29 M64 -18 Q73 -25 82 -26
             M82 -18 Q89 -21 99 -20 M36 -15 Q44 -6 53 -3 M53 -18 Q62 -7 75 -4
             M73 -18 Q83 -10 97 -8 M93 -17 L112 -11"
          fill="none" stroke="#c9db8d" stroke-width="1.25" opacity=".8"/>
    <path d="M0 0 Q11 -8 23 -11 Q63 -29 137 -9 Q64 -25 24 -9 Q12 -6 1 4"
          fill="#a5bb6e" stroke="#486c43" stroke-width=".7"/>
  </g>`;
}

export function bud(x, y, scale = 1, angle = 0, resting = false) {
  return `<g transform="translate(${x} ${y}) rotate(${angle}) scale(${scale})"
          stroke="${resting ? "#7a4c24" : green}" stroke-width="1.3">
    <path d="M-1 0 Q-16 -9 0 -26 Q13 -9 2 0Z" fill="${resting ? "#c39755" : "#afc965"}"/>
    <path d="M-2 0 Q-10 -5 -8 -17 Q-4 -9 3 -8 L2 0" fill="${resting ? "#986638" : "#46835e"}"/>
    <path d="M-3 0 Q-7 -8 8 -14 Q10 -4 3 0Z" fill="${resting ? "#daaf6e" : "#81ad5c"}"/>
  </g>`;
}

function scars(x, y) {
  return `<g transform="translate(${x} ${y})" fill="none" stroke-width="2">
    <path d="M-7 -4 Q0 0 7 -4 M-7 0 Q0 4 7 0 M-7 4 Q0 8 7 4" stroke="#623f21"/>
    <path d="M-6 -3 Q0 1 6 -3 M-6 1 Q0 5 6 1" stroke="#edcd8c"/>
  </g>`;
}

function stopped(x, y) {
  return `<g transform="translate(${x} ${y})">
    <path d="M-4 3 Q-7 -4 -4 -12 L-1 -9 L3 -14 L4 3Z" fill="#835136" stroke="#593720" stroke-width="1.5"/>
    <path d="M-2 0 L-3 -8" stroke="#e9b875" stroke-width="1.6"/>
  </g>`;
}

// Leaders end beside the feature so the mark itself stays legible.
function label(text, x, y, tx, ty, color = green) {
  const left = x < tx, dx = left ? 1 : -1;
  return `<g fill="${color}">
    <path d="M${x + 8*dx} ${y-5} h${20*dx} L${tx} ${ty}" fill="none" stroke="${color}" stroke-width="1.2"/>
    <circle cx="${tx}" cy="${ty}" r="2.3"/>
    <text x="${x}" y="${y}" text-anchor="${left ? "end" : "start"}"
          font-family="system-ui, sans-serif" font-weight="550" font-size="17">${text}</text>
  </g>`;
}

const initial = "The growing tip and a bud in a leaf axil are both visible above a leaf scar.";
const descriptions = {
  mono: [initial, "The terminal bud is resting. Protective scales cover its tip.",
    "The terminal bud has opened again, leaving a ring of scale scars.",
    "The same apex has extended twice more. Two bands of scale scars mark the successive breaks."],
  relay: [initial, "The terminal tip has died. An axillary bud is opening below it.",
    "A lateral shoot overtops the dead tip. Its own apex is active.",
    "A second lateral shoot now leads. Two dead tips mark the successive changes of axis."],
};

export function apexDiagram(mode, step) {
  if ((mode !== "mono" && mode !== "relay") || !Number.isInteger(step) || step < 0 || step > 3)
    throw new RangeError("Invalid shoot history or stage");
  const relay = mode === "relay";
  let twig = stem("M240 265 C239 233 246 201 240 173", 13)
    + stem("M240 176 Q239 157 240 149", 10)
    + leaf(242, 222, -1.05) + leaf(241, 174, 1)
    + `<path d="M234 243 Q240 241 246 243 Q240 256 234 243Z" fill="#e1c08e" stroke="#6b552e"/>
       <path d="M238 245 h.5 M241 245 h.5" stroke="#704623" stroke-width="1.5"/>`;
  let notes = label("Leaf scar", 161, 265, 229, 246);
  if (step < 2) {
    const dead = relay && step === 1;
    twig += dead ? stopped(240,149) + bud(245,170,.91,30)
                 : bud(240,149,step ? .8 : 1,0,step === 1) + bud(245,170,.59,30,true);
    notes += label(dead ? "Dead tip" : step ? "Resting bud" : "Terminal bud", 162, 93, 229, 135)
      + label(dead ? "Bud opens" : "Axillary bud", 332, 109, dead ? 260 : 255, dead ? 151 : 155, dead ? russet : green);
  } else {
    twig += relay
      ? stopped(240,149) + stem("M242 173 C277 143 252 126 249 93", 9, true)
      : bud(245,170,.59,30,true) + stem("M240 149 Q240 119 249 93",9) + scars(240,149);
    const node = relay ? 254 : 243;
    twig += leaf(node, 117, -.88);
    notes += label(relay ? "Dead tip" : "Scale scars", 152, 162, 229, relay ? 141 : 149);
    if (step === 2) {
      twig += bud(249,93) + bud(node-3,114,.53,-36,true);
      notes += label(relay ? "New leader" : "Same apex", 164, 52, 237, 78)
        + (relay ? label("Lateral shoot", 340, 123, 270, 143, russet) : "");
    } else {
      twig += relay
        ? stopped(249,93) + stem("M251 116 C207 86 237 73 240 41", 8, true)
        : bud(node-3,114,.53,-36,true) + stem("M249 93 Q248 67 240 41",8) + scars(249,93);
      twig += leaf(relay ? 236 : 244, 62, .68) + bud(240,41,.93);
      notes += label(relay ? "New leader" : "Same apex", 161, 36, 228, 28)
        + label(relay ? "Second stub" : "New scars", 330, 100, 261, relay ? 84 : 93);
    }
  }
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 480 290" role="img"
    aria-label="${descriptions[mode][step]}" stroke-linejoin="round">${twig}${notes}</svg>`;
}

// Abraded bark preserves too little information to replay the apex history.
export function wornTwig() {
  const branch = stem("M240 268 C225 180 260 132 241 54",19)
    + leaf(247,92,.98) + leaf(239,61,-.94) + bud(241,56,1.1)
    + `<path d="M239 128 l-2 17 M248 112 l1 22 M237 198 l-3 17
                M242 212 l-1 32 M235 244 l1 12 M248 143 l-3 16"
             fill="none" stroke="#794727" opacity=".65" stroke-width="1.8"/>
       <path d="M234 172 q6 4 14 0 M240 175 l3 1"
             stroke="#713f2c" fill="none" stroke-width="2.5" opacity=".7"/>`;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 480 290" role="img"
    aria-label="One faint scar survives on the worn bark. The earlier tip cannot be identified.">
    ${branch}${label("Worn bark",141,222,221,210)}${label("Faint scar",324,149,255,173,russet)}</svg>`;
}
