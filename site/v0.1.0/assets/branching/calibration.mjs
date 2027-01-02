import { initialize } from "./model.mjs";

// The CSV is the same teaching sample as the Julia exercise. Only the
// three tagged training plants contribute to the controls and targets.
export function readSheet(text) {
  const [header, ...lines] = text.trim().split(/\r?\n/);
  const fields = header.split(",");
  const rows = lines.map(line => Object.fromEntries(line.split(",").map((value, i) =>
    [fields[i], i < 2 ? value : Number(value)])));
  const fit = rows.filter(r => r.group === "fit");
  const check = rows.find(r => r.group === "check");
  const sum = key => fit.reduce((s, r) => s + r[key], 0);
  const mean = key => sum(key) / fit.length;
  const length = sum("leader_cm") / sum("main_segments");
  return {length, angle: mean("insertion_deg"), leader: mean("leader_cm"),
          first: mean("first_lateral_flush"), secondaries: mean("order2_shoots"), check};
}

export function measure(tree) {
  let leader = 0, laterals = 0, secondaries = 0;
  for (const r of tree.rows) {
    if (!r.rank) continue;
    if (r.order === 0) leader += Math.hypot(...r.tip.map((v,i) => v-r.base[i]));
    if (r.rank === 1 && r.order === 1) ++laterals;
    if (r.rank === 1 && r.order === 2) ++secondaries;
  }
  return {leader, laterals, secondaries, segments:tree.segments};
}

// The teaching files use a 180° divergence. Show their x-z plane at a
// common scale and draw one point per developed segment, including tips.
function diagram(svg, tree, target, step) {
  const x = p => 166+32*p[0], y = p => 239-32*p[2];
  const draw = (tag, attrs, text) => {
    const n = document.createElementNS("http://www.w3.org/2000/svg",tag);
    for (const [k,v] of Object.entries(attrs)) n.setAttribute(k,v);
    if (text) n.textContent = text;
    svg.append(n);
  };
  svg.replaceChildren();
  draw("path", {d:"M15 240H302",stroke:"var(--hair)"});
  for (let cm=0;cm<=6;cm+=2) {
    const py = 239 - cm*32;
    draw("path",{d:`M29 ${py}H300`,stroke:"var(--hair)","stroke-dasharray":"2 5"});
    draw("text",{x:10,y:py+4}, String(cm));
  }
  draw("text",{x:6,y:21},"cm");
  if (step === 0) {
    const py = 239 - 32*target.leader;
    draw("path",{d:`M47 ${py}H293`,class:"target"});
    draw("text",{x:184,y:py-8},`Target ${target.leader.toFixed(1)} cm`);
  }
  if (step === 3) {
    const origin = tree.rows.find(r => r.order === 1 && r.rank === 1).base;
    const theta = target.angle*Math.PI/180;
    draw("path",{d:`M${x(origin)} ${y(origin)}l${-110*Math.sin(theta)} ${-110*Math.cos(theta)}`,class:"target"});
  }
  for (const {rank,base,tip,order} of tree.rows) {
    if (!rank) continue;
    const color = ["var(--main-axis)","var(--side-axis)","var(--third-axis)"][order];
    draw("line",{x1:x(base),y1:y(base),x2:x(tip),y2:y(tip),stroke:color,
                 "stroke-width":6-order,"stroke-linecap":"round"});
    draw("circle",{cx:x(tip),cy:y(tip),r:4,fill:color,stroke:"var(--paper)","stroke-width":1.5});
  }
}

async function start(lab) {
  const load = async path => {
    const r = await fetch(new URL(path,import.meta.url));
    if (!r.ok) throw Error("Missing teaching file");
    return r;
  };
  const [code, csv] = await Promise.all([load("./tree.wasm"),load("../calibration.csv")]);
  const simulate = await initialize(await code.arrayBuffer());
  const target = readSheet(await csv.text());
  const get = id => lab.querySelector("#fit-"+id);
  const length = get("length"), angle = get("angle");
  const stages = [...lab.querySelectorAll("fieldset")];
  const choice = name => Number(lab.querySelector(`input[name="${name}"]:checked`).value);
  let step = 0;
  function refresh() {
    stages.forEach((f,i) => f.hidden = i !== step);
    get("progress").textContent = "Step "+(step+1)+" of 5";
    get("back").disabled = step === 0;
    get("next").textContent = step === 4 ? "Start again" : step === 3 ? "Test on D" : "Next step";
    get("length-value").value = (+length.value).toFixed(1)+" cm";
    get("angle-value").value = angle.value+"°";
    const order = step === 0 ? 0 : step === 1 ? 1 : choice("fit-order");
    const immediate = step === 1 ? choice("fit-timing") : 0;
    const run = stage => simulate(stage,order,immediate,+length.value,step>=3 ? +angle.value : 60,180,10000);
    const tree = run(3), stats = measure(tree);
    const first = step === 1 ? [1,2,3].find(s => measure(run(s)).laterals > 0) : 0;
    diagram(get("plot"),tree,target,step);
    const check = target.check;
    const observations = [
      [stats.leader, target.leader, "Leader length",v => v.toFixed(1)+" cm"],
      [first, target.first, "First visible lateral", v => "Flush "+v],
      [stats.secondaries, target.secondaries, "Developed order 2 shoots", String],
      [+angle.value, target.angle, "Insertion setting", v => v+"°"],
      [stats.segments, check.segments, "Segments on plant D", String]
    ];
    const [predicted, observed, label, fmt] = observations[step];
    const matched = Math.abs(predicted-observed)<1e-5;
    get("observed").textContent = fmt(observed);
    get("predicted").textContent = fmt(predicted);
    get("metric").textContent = label;
    get("plot").setAttribute("aria-label", `Stage 3. ${stats.segments} segments. ${stats.laterals} developed laterals and ${stats.secondaries} order 2 shoots.`);
    const hints = ["Divide the mean leader length by three.",
      "A bud seen in flush 1 opens during the next flush.",
      "Follow the lower green branch. Can it carry a shoot?",
      "Align the first branch with the dashed guide."];
    const feedback = ["Three equal internodes now span the mean measured length.",
      "Two side shoots have extended by flush 3. A third bud is still waiting.",
      "The orange segment belongs to a branch on a branch.",
      "The insertion angle now matches the mean on plants A to C."];
    get("feedback").textContent = step === 4 ?
      `The leader is ${stats.leader.toFixed(1)} cm versus ${check.leader_cm.toFixed(1)} cm observed. The model predicts an extra order 2 shoot. Check its bud history.` :
      matched ? feedback[step] : hints[step];
    get("next").disabled = !matched && step < 4;
    get("estimate").hidden = matched || step === 4;
  }
  get("estimate").onclick = () => {
    if (step === 0) length.value = target.length.toFixed(1);
    if (step === 1) get("delayed").checked = true;
    if (step === 2) get("third").checked = true;
    if (step === 3) angle.value = target.angle;
    refresh();
  };
  get("back").onclick = () => { if (step > 0) --step; refresh(); };
  get("next").onclick = () => {
    if (step === 4) {
      for (const input of lab.querySelectorAll("input")) {
        if (input.type === "radio") input.checked = input.defaultChecked;
        else input.value = input.defaultValue;
      }
      step = 0;
    } else ++step;
    refresh();
  };
  lab.addEventListener("input",refresh);
  refresh();
  get("status").hidden = true;
  get("activity").hidden = false;
}

if (typeof document !== "undefined") {
  const lab = document.getElementById("calibration-lab");
  if (lab) start(lab).catch(error => console.warn("Calibration guide",error));
}
