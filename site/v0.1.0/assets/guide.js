// The last frame is an ordinary image, including when scripting is disabled.
function mountGrowth(figure, title, end, rows, autoplay) {
  const img = figure.querySelector("img");
  const last = 5 * rows - 1;
  img.alt = title + " at stage " + end;
  const sheet = new Image();
  sheet.onload = () => {
    const player = document.createElement("figure");
    player.className = "growth";
    player.innerHTML = '<figcaption></figcaption><div class="frame" role="img"></div>' +
      '<div class="controls"><button type="button">Play</button>' +
      '<input type="range" min="0" step="1"><output></output></div>';
    const [caption, frame, controls] = player.children;
    const [button, slider, label] = controls.children;
    caption.textContent = title;
    slider.max = last;
    slider.setAttribute("aria-label", title + " growth stage");
    frame.style.backgroundImage = 'url("' + sheet.src + '")';
    frame.style.backgroundSize = "500% " + rows * 100 + "%";
    let timer;
    function draw(index) {
      slider.value = index;
      frame.style.backgroundPosition = (index % 5) * 25 + "% " +
        (rows === 1 ? 0 : Math.floor(index / 5) * 25) + "%";
      label.textContent = "Stage " + Number((end * index / last).toFixed(3));
      slider.setAttribute("aria-valuetext", label.textContent);
      frame.setAttribute("aria-label", title + ", " + label.textContent);
    }
    function pause() {
      clearTimeout(timer);
      timer = undefined;
      button.textContent = "Play";
    }
    function play() {
      button.textContent = "Pause";
      const i = Number(slider.value);
      draw(i === last ? 1 : i + 1);
      timer = setTimeout(play, i === last - 1 ? 3200 : rows === 1 ? 950 : 255);
    }
    button.onclick = () => timer ? pause() : play();
    slider.oninput = () => { pause(); draw(Number(slider.value)); };
    draw(last);
    img.replaceWith(player);
    if (autoplay && !matchMedia("(prefers-reduced-motion: reduce)").matches) {
      button.textContent = "Pause";
      timer = setTimeout(play, 2800);
    }
  };
  sheet.src = img.src.replace("-final.webp", ".webp");
}

function mountOrganLibrary(frame) {
  const params = new URLSearchParams(location.search);
  const url = new URL(frame.src);
  const mesh = params.get("mesh");
  const skeleton = params.get("skeleton");
  if (mesh && /^[A-Za-z0-9][\w.-]*$/.test(mesh)) url.searchParams.set("mesh", mesh);
  if (["compound", "blade", "traced", "procedural", "none"].includes(skeleton))
    url.searchParams.set("skeleton", skeleton);
  if (params.get("overlay") === "skeleton") url.searchParams.set("overlay", "skeleton");
  if (url.href !== frame.src) frame.src = url.href;
  // Keep the frame tall enough for the current results. Browsers may
  // isolate local files, in which case the frame has its own scrollbar.
  if (!window.ResizeObserver) return;
  let observer;
  function resize() {
    const main = frame.contentDocument?.querySelector("main");
    if (!main) return;
    observer?.disconnect();
    observer = new ResizeObserver(() => { frame.height = main.offsetHeight; });
    observer.observe(main);
  }
  frame.addEventListener("load", resize);
  resize();
}

function guide() {
  const library = document.querySelector("#plantgeom-organ-library");
  if (library) mountOrganLibrary(library);
  const hero = document.querySelector(".VPHero .image");
  if (hero) mountGrowth(hero, "Coffea arabica", 3, 5, true);
  document.querySelectorAll("[data-growth]").forEach(el =>
    mountGrowth(el, el.dataset.growth, Number(el.dataset.end), Number(el.dataset.rows), false));
  const field = document.querySelector("#law-search");
  if (!field) return;
  const rows = [...document.querySelectorAll(".law-list tbody tr")];
  const count = document.querySelector("#law-count");
  function filter() {
    const terms = field.value.toLowerCase().split(/\s+/);
    let shown = 0;
    for (const row of rows) {
      row.hidden = !terms.every(t => row.textContent.toLowerCase().includes(t));
      if (!row.hidden) shown++;
    }
    for (const section of document.querySelectorAll(".law-list section"))
      section.hidden = !section.querySelector("tbody tr:not([hidden])");
    count.textContent = shown + " of " + rows.length + " laws";
  }
  field.oninput = filter;
  filter();
}
if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", guide);
else guide();
