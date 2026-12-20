// The stage slider picks a frame. Max sets the stop for both the slider
// and playback. The caller supplies live growth or a recorded Julia run.
function createGrowthTimeline(stage, maximum, run, render) {
  let timer = null, paused = false;
  const label = stage.parentElement.querySelector('output[for="' + stage.id + '"]');
  function stop(resume = false) {
    clearInterval(timer);
    timer = null;
    paused = resume;
    run.textContent = paused ? "Resume" : "Grow";
  }
  function show(playing) {
    label.value = stage.value;
    render(playing);
  }
  function configure(opening, limit) {
    stop();
    maximum.replaceChildren();
    for (let i = 1; i <= limit; ++i) maximum.add(new Option(i, i));
    maximum.value = stage.max = String(limit);
    stage.value = opening;
    label.value = stage.value;
    run.disabled = +stage.min === limit;
  }
  maximum.onchange = () => {
    stop();
    stage.max = maximum.value;
    stage.value = stage.max;
    run.disabled = +stage.min === +stage.max;
    show(false);
  };
  stage.oninput = () => { stop(); show(false); };
  run.onclick = () => {
    if (timer) return stop(true);
    if (!paused) stage.value = stage.min;
    run.textContent = "Pause";
    timer = setInterval(() => {
      stage.stepUp();
      if (stage.value === stage.max) stop();
      show(true);
    }, Math.min(850, 10000 / +stage.max));
    show(true);
  };
  document.addEventListener("visibilitychange", () => {
    if (document.hidden && timer) stop(true);
  });
  return {configure, stop};
}
