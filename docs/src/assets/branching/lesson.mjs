import { initialize, followBud } from "./model.mjs";
import { apexDiagram, wornTwig } from "./apex.mjs";
import { readTree, counts, population, stats, fieldCounts, coffeeDiagram, timingDiagram, distribution } from "./reading.mjs";

// The first two comparisons are generic. Coffee panels replay the Julia
// example so that the field tree's single lateral never stands in for a pair.
const lessons = [
  ["Tip", "Which bud continued the stem?",
   "One tip keeps growing (monopodial), or a side shoot takes over (sympodial). Follow each twig from base to tip.",
   ["Monopodial", "Sympodial", "Faint mark"]],
  ["Timing", "When does the side shoot extend?",
   "Follow the axillary bud at node 1. Each step adds one node to the main stem. Count the green segments on the side shoot.", []],
  ["Axes", "What grows from a coffee node?",
   "Build the skeleton in layers. Look down the trunk to see how successive pairs turn through a quarter turn.",
   ["Trunk", "+ Primaries", "+ Secondaries"]],
  ["Rank", "Which branch had more time?",
   "Find rank 8 and then rank 18. Count the newer trunk nodes above each attachment. Orange highlights any primaries there.",
   ["Rank 8", "Rank 18", "Rank 22"]],
  ["Spread", "Do the same rules give the same plant?",
   "Compare 20 seeds at stage 3. Orange marks the selected seed among the green dots. The vertical line marks the published mean for irrigated Rubi at S3.",
   ["Trunk", "Primaries", "Secondaries"]]
];
const targets = [22.8,27.8,16.7];
const tipNotes = [
  ["Two buds are visible. Either could lead the next extension.",
   "Scales protect the resting terminal bud. The apex is still alive.",
   "The same tip has resumed growth. Its shed scales left a band of scars.",
   "Two bands suggest two rest boundaries on a single axis. The intervening time remains unknown."],
  ["The terminal bud and the bud beside the leaf are both present.",
   "The tip has died. The axillary bud below it starts to grow.",
   "The new shoot extends past the old tip. Trace the junction beside the stub.",
   "Two stubs reveal successive relays. Check other shoots for the same pattern and look for signs of injury."]
];

export function mount(root, simulate) {
  const get = id => root.querySelector("#read-"+id);
  const tabs = get("steps"), options = get("choices"), range = get("stage"), play = get("play");
  let step = 0, timer, field, latestFile = 0;
  let choices, frames;
  const makeButton = (text, click) => {
    const b = document.createElement("button");
    b.type = "button";
    b.textContent = text;
    b.onclick = click;
    return b;
  };
  lessons.forEach(([name],i) => {
    const button = makeButton(name,()=>show(i));
    button.dataset.number = i+1;
    tabs.append(button);
  });
  function stop() {
    clearInterval(timer);
    timer = null;
    play.textContent = "Replay";
  }
  function show(i) {
    stop();
    step = i;
    const [,title,prompt,labels] = lessons[i];
    [...tabs.children].forEach((tab,k)=>k===step ? tab.setAttribute("aria-current","step") : tab.removeAttribute("aria-current"));
    get("heading").textContent = title;
    get("prompt").textContent = prompt;
    get("back").disabled = step === 0;
    get("next").textContent = step === 4 ? "Start again" : "Next · "+lessons[i+1][0];
    options.replaceChildren(...labels.map((label,k)=>makeButton(label,()=>{
      stop();
      if (step === 3) frames[3] = [8,18,22][k];
      else choices[step] = k;
      if (step === 0 && k !== 2 && !matchMedia("(prefers-reduced-motion: reduce)").matches) replay();
      else {
        if (step === 0) frames[step] = +range.max;
        render();
      }
    })));
    options.hidden = labels.length===0;
    get("bud-link").hidden = step !== 1;
    play.hidden = step >= 3;
    get("top").hidden = true;
    get("import").hidden = step !== 4;
    range.min = [0,1,1,1,2026][step];
    range.max = [3,3,24,24,2045][step];
    range.setAttribute("aria-label",["Shoot history","Main stem node","Trunk metamer count","Attachment rank","Simulation seed"][step]);
    get("source").textContent = ["Illustrated twig", simulate ? "Live Wasm · one node per step" : "Field tree · reference counts",
      "Julia replay · coffee 2026","Julia replay · coffee 2026","Julia ensemble · stage 3"][step];
    render();
    if (root.getBoundingClientRect().top < -8) {
      root.scrollIntoView({block:"start",behavior:"instant"});
    }
  }

  function render() {
    const k=choices[step], frame=frames[step];
    range.value=frame;
    [...options.children].forEach((b,i)=>b.setAttribute("aria-pressed",step===3 ? frame===[8,18,22][i] : i===k));
    let image, position, headline, note;
    const unknown = step === 0 && k === 2;
    get("timeline").hidden = unknown || (step === 1 && !simulate);
    if (unknown) {
      image=wornTwig();
      headline="Unresolved · keep both hypotheses";
      note="A single worn scar could be a leaf scar. Leave the event unknown. Check a younger shoot of the same kind for intact marks before reconstructing a pause or a relay.";
      position="";
    } else if (step===0) {
      image=apexDiagram(k ? "relay" : "mono",frame);
      position=`View ${frame+1} / 4`;
      headline=k ? "Sympodial · a lateral takes over" : "Monopodial · the same tip continues";
      note=tipNotes[k][frame];
    } else if (step===1) {
      if (simulate) {
        image=timingDiagram(followBud(simulate,frame,1), followBud(simulate,frame,0));
        position=`Step ${frame} / 3`;
        [headline,note]=[
          ["Node 1 · No side shoot has extended yet",
           "The bud on the left starts developing straight away (syllepsis). The one on the right rests (prolepsis). Neither has produced an internode yet."],
          ["Node 2 · The first side shoot extends",
           "On the left, the first lateral internode grows as the main stem reaches node 2. On the right, the bud has waited one step and still has no internode."],
          ["Node 3 · The delayed shoot extends",
           "Both stems reach node 3. The immediate shoot adds its second internode as the delayed shoot adds its first. The length of the rest can vary in nature."]
        ][frame-1];
      } else {
        image='<span>Side internodes at node 1 over steps 1, 2 and 3<br>Immediate (syllepsis) · 0, 1, 2<br>Delayed (prolepsis) · 0, 0, 1</span>';
        position="";
        headline="The live comparison needs WebAssembly GC.";
        note="Use the step table below. The other four steps work independently.";
      }
    } else if (step===2) {
      const axes = readTree(2026,frame*1250);
      const [,p,s] = counts(axes);
      const top = get("top").getAttribute("aria-pressed")==="true" && k>0;
      get("top").hidden = !k;
      get("top").textContent = top ? "Side view" : "Top view";
      image=coffeeDiagram(axes,k,null,top);
      position=`Node ${frame} / 24`;
      headline=["PA1 · orthotropic trunk",`PA2 · ${p} primary axes initiated`,`PA3 · ${s} secondary axes extended`][k];
      note=["One apex keeps building the trunk. Select + Primaries to reveal the lateral buds that developed.",
        "Green primaries grow out immediately. Each eligible node has two possible positions. Dots at the tip include new axes still waiting for their first internode.",
        "Orange secondary shoots arise on primaries after a delay. A shoot counts here once its first internode has extended."][k];
    } else if (step===3) {
      const axes = readTree(2026);
      const pair = axes.filter(a=>a.parent===1 && a.rank===frame);
      image=coffeeDiagram(axes,1,frame);
      position=`Rank ${frame} / 24`;
      headline=`24 − ${frame} = ${24-frame} newer nodes`;
      note=pair.length ?
        `${pair.length===1?"One primary":"Two primaries"} at this rank. Metamers on each axis · ${pair.map(a=>a.count).join(" and ")}. ${frame===24?"These axes have just been initiated.":"The count above is a relative clock for immediate branches. Each branch has its own emission rhythm."}` :
        frame<7 ? "This node lies below the first primary in this simulation. A count of newer nodes cannot date a missing shoot." :
        "No primary developed at this rank. In the field, check for scars of a lost branch before coding an empty site.";
    } else {
      image=distribution(k,frame,field,targets[k]);
      position=`Seed ${frame}`;
      const v=counts(readTree(frame))[k];
      const descr = s=>`mean ${s.mean.toFixed(1)} · SD ${s.sd.toFixed(2)}`;
      const sim=stats(population.map(p=>p.values[k]));
      headline=`${v} ${["trunk metamers","initiated primaries","extended secondaries"][k]}`;
      note=`Simulation ${descr(sim)}. ${field ? "Local S3 "+descr(stats(field.map(row=>row[k])))+"." : "Published S3 mean "+targets[k]+"."} `+
        ["Every simulated trunk has 24 metamers. Changing the seed alone cannot vary this count.",
        "Check whether a field branch must have extended to be recorded. The model includes newly initiated primaries.",
        "Check the number of eligible primary nodes and the time available for branching before fitting a plant effect."][k];
    }
    get("plot").innerHTML=image;
    get("position").textContent=position;
    range.setAttribute("aria-valuetext",position);
    get("result").textContent=headline;
    get("note").textContent=note;
  }
  function replay() {
    frames[step]=+range.min;
    render();
    play.textContent="Stop";
    timer=setInterval(()=>{
      frames[step]++;
      render();
      if (frames[step]>=+range.max) stop();
    }, [1050,2400,220][step]);
  }
  play.onclick=()=>timer ? stop() : replay();
  range.oninput=()=>{stop(); frames[step]=+range.value; render();};
  get("top").onclick=()=>{
    get("top").setAttribute("aria-pressed",get("top").getAttribute("aria-pressed")!=="true");
    render();
  };
  const upload = get("file");
  function clearTable() {
    latestFile++;
    field=null;
    get("message").textContent="";
    get("clear").hidden=true;
    upload.value="";
  }
  upload.onchange=async()=>{
    const file=upload.files[0];
    if (!file) return;
    clearTable();
    const version=latestFile;
    try {
      if (file.size>2_000_000) throw Error("Choose a count table under 2 MB.");
      const text=await file.text();
      if (version!==latestFile) return;
      field=fieldCounts(text);
      get("message").textContent="10 local plants added.";
      get("clear").hidden=false;
    } catch (e) {
      if (version!==latestFile) return;
      get("message").textContent=e.message;
    }
    render();
  };
  get("clear").onclick=()=>{clearTable();render();};
  function reset(opening=0){
    clearTable();
    choices=[0,0,0,0,2];
    frames=[3,1,24,8,2026];
    get("top").setAttribute("aria-pressed","false");
    show(opening);
  }
  get("back").onclick=()=>show(step-1);
  get("next").onclick=()=>step===4 ? reset() : show(step+1);
  document.addEventListener("visibilitychange",()=>{if(document.hidden) stop();});
  reset(new URLSearchParams(location.search).get("step")==="timing" ? 1 : 0);
  get("activity").hidden=false;
  get("status").hidden=true;
}

if (typeof document !== "undefined") {
  const root=document.getElementById("reading-lab");
  if (root) {
    let kernel;
    try {
      const res=await fetch(new URL("./tree.wasm",import.meta.url));
      if (!res.ok) throw Error("Missing Wasm");
      kernel=await initialize(await res.arrayBuffer());
    } catch {
      // Only the second panel depends on the field-tree Wasm module.
    }
    mount(root,kernel);
  }
}
