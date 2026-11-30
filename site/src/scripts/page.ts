const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
const sleep = (ms: number) => new Promise((r) => setTimeout(r, reduce ? 0 : ms));
const $ = <T extends Element = HTMLElement>(s: string, root: ParentNode = document) => root.querySelector(s) as T | null;

function onVisible(el: Element, run: () => void, threshold = 0.35) {
  const io = new IntersectionObserver((entries) => {
    if (entries.some((e) => e.isIntersecting)) {
      io.disconnect();
      run();
    }
  }, { threshold });
  io.observe(el);
}

async function typeInto(el: HTMLElement, text: string, speed = 24) {
  for (let i = 0; i <= text.length; i++) {
    el.textContent = text.slice(0, i);
    await sleep(speed);
  }
}

function reveals() {
  const io = new IntersectionObserver((entries) => {
    for (const e of entries) if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); }
  }, { threshold: 0.12, rootMargin: "0px 0px -8% 0px" });
  document.querySelectorAll(".reveal").forEach((el) => io.observe(el));
}

function hero() {
  const island = $("#island");
  const sel = $("#sel");
  const dims = $("#sel-dims");
  const plans = $("#plans");
  const page = $(".page");
  const resName = $("#res-name");
  const desktop = $("#desktop");
  const flash = $("#flash");
  const area = $("[data-act]");
  if (!island || !sel || !dims || !plans || !page || !resName || !desktop || !flash || !area) return;

  const names = ["safari-lumen-pricing.png", "slack-release-notes-pricing-build.png", "preview-invoice-details.png", "safari-northwind-overview.png"];
  let hovering = false;
  let round = 0;
  const set = (mode: string) => { island.dataset.mode = mode; };

  island.addEventListener("mouseenter", () => { hovering = true; set("menu"); });
  island.addEventListener("mouseleave", () => { hovering = false; set("closed"); });

  const waitIdle = async () => { while (hovering) await sleep(200); };

  async function selection() {
    const p = page!.getBoundingClientRect();
    const t = plans!.getBoundingClientRect();
    const x = t.left - p.left - 6, y = t.top - p.top - 6, w = t.width + 12, h = t.height + 12;
    sel!.style.left = `${x}px`; sel!.style.top = `${y}px`; sel!.style.width = "0px"; sel!.style.height = "0px";
    sel!.classList.add("on");
    const steps = 26;
    for (let i = 1; i <= steps; i++) {
      const k = 1 - Math.pow(1 - i / steps, 3);
      sel!.style.width = `${w * k}px`; sel!.style.height = `${h * k}px`;
      dims!.textContent = `${Math.round(w * k * 2)} × ${Math.round(h * k * 2)}`;
      await sleep(30);
    }
    await sleep(380);
    sel!.classList.remove("on");
    flash!.classList.remove("go"); void flash!.offsetWidth; flash!.classList.add("go");
  }

  async function loop() {
    if (reduce) { set("result"); resName!.textContent = names[0]; resName!.classList.add("done"); return; }
    await sleep(900);
    while (true) {
      await waitIdle();
      const name = names[round % names.length];
      set("menu");
      await sleep(900);
      area!.classList.add("on");
      await sleep(500);
      area!.classList.remove("on");
      if (hovering) continue;
      set("closed");
      await sleep(350);
      await selection();
      set("busy");
      await sleep(1300);
      resName!.textContent = ""; resName!.classList.remove("done");
      set("result");
      await sleep(380);
      await typeInto(resName!, name, 30);
      resName!.classList.add("done");
      const li = document.createElement("li");
      li.className = "file new hl";
      li.innerHTML = `<span class="ficon"></span><span class="fname mono"></span>`;
      (li.querySelector(".fname") as HTMLElement).textContent = name;
      desktop!.prepend(li);
      requestAnimationFrame(() => requestAnimationFrame(() => li.classList.remove("new")));
      while (desktop!.children.length > 3) desktop!.lastElementChild!.remove();
      await sleep(2600);
      li.classList.remove("hl");
      if (!hovering) set("closed");
      round++;
      await sleep(1800);
    }
  }

  if (reduce) loop(); else onVisible(island, loop, 0.1);
}

function renames() {
  const list = $("#renames");
  if (!list) return;
  const fill = async () => {
    for (const row of Array.from(list.querySelectorAll<HTMLElement>("[data-to]"))) {
      const to = row.querySelector(".to") as HTMLElement;
      row.classList.add("typing");
      await typeInto(to, row.dataset.to ?? "", 22);
      row.classList.remove("typing");
      await sleep(140);
    }
  };
  if (reduce) fill(); else onVisible(list, fill);
}

function safeCopy() {
  const toggle = $<HTMLInputElement>("#safe-toggle");
  const clip = $("#clip");
  if (!toggle || !clip) return;
  if (reduce) { toggle.addEventListener("change", () => { clip.dataset.safe = String(toggle.checked); }); return; }
  clip.dataset.safe = "false";
  toggle.addEventListener("change", () => { clip.dataset.safe = String(toggle.checked); });
  onVisible(clip, async () => {
    await sleep(700);
    clip.dataset.safe = String(toggle.checked);
  }, 0.6);
}

function libraries() {
  const escape = (t: string) => t.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  document.querySelectorAll<HTMLElement>("[data-library]").forEach((lib) => {
    const input = lib.querySelector<HTMLInputElement>("[data-input]");
    const cards = Array.from(lib.querySelectorAll<HTMLButtonElement>("[data-shot]"));
    const panes = Array.from(lib.querySelectorAll<HTMLElement>("[data-insp-for]"));
    const title = lib.querySelector<HTMLElement>("[data-title]");
    const empty = lib.querySelector<HTMLElement>("[data-empty]");
    if (!input || !title || !empty) return;

    const select = (i: number) => {
      cards.forEach((c) => c.classList.toggle("on", Number(c.dataset.shot) === i));
      panes.forEach((p) => { p.hidden = Number(p.dataset.inspFor) !== i; });
    };

    const mark = (el: HTMLElement, text: string, q: string) => {
      el.textContent = "";
      if (!q) { el.textContent = text; return; }
      for (const part of text.split(new RegExp(`(${escape(q)})`, "ig"))) {
        if (part.toLowerCase() === q) { const m = document.createElement("mark"); m.textContent = part; el.append(m); }
        else el.append(part);
      }
    };

    const apply = () => {
      const q = input.value.trim().toLowerCase();
      let hits = 0, firstHit = -1;
      for (const card of cards) {
        const i = Number(card.dataset.shot);
        const match = !q || (card.dataset.text ?? "").includes(q);
        (card.parentElement as HTMLElement).hidden = !match;
        const snip = card.querySelector<HTMLElement>("[data-snip]");
        const lines = Array.from(panes[i].querySelectorAll<HTMLElement>("[data-line]"));
        if (snip) {
          const line = q && match ? lines.map((l) => l.dataset.line ?? "").find((l) => l.toLowerCase().includes(q)) : "";
          if (line) mark(snip, line, q); else snip.textContent = "";
        }
        lines.forEach((l) => mark(l, l.dataset.line ?? "", match ? q : ""));
        if (match) { hits++; if (firstHit < 0) firstHit = i; }
      }
      title.innerHTML = q ? `${hits} result${hits === 1 ? "" : "s"}` : `Today <span>${cards.length}</span>`;
      empty.hidden = hits > 0;
      const current = cards.find((c) => c.classList.contains("on"));
      if (firstHit >= 0 && (!current || (current.parentElement as HTMLElement).hidden)) select(firstHit);
    };

    cards.forEach((c) => c.addEventListener("click", () => select(Number(c.dataset.shot))));
    input.addEventListener("input", apply);
    apply();

    const auto = lib.closest<HTMLElement>("[data-autotype]")?.dataset.autotype;
    if (auto) {
      const typeIt = async () => {
        if (document.activeElement === input || input.value) return;
        for (const ch of auto) {
          if (document.activeElement === input) return;
          input.value += ch;
          apply();
          await sleep(110);
        }
      };
      if (reduce) { input.value = auto; apply(); } else onVisible(lib, typeIt, 0.5);
    }
  });
}

function editor() {
  const ed = $("[data-editor]");
  if (!ed) return;
  if (reduce) ed.classList.add("in"); else onVisible(ed, () => ed.classList.add("in"), 0.5);
  for (const group of ["[data-tool]", "[data-color]"]) {
    const buttons = Array.from(ed.querySelectorAll<HTMLElement>(group));
    buttons.forEach((b) => b.addEventListener("click", () => buttons.forEach((x) => x.classList.toggle("on", x === b))));
  }
}

function beautify() {
  const root = $("[data-beautify]");
  const art = $("[data-art]");
  if (!root || !art) return;
  const swatches = Array.from(root.querySelectorAll<HTMLElement>("[data-swatch]"));
  swatches.forEach((b) => b.addEventListener("click", () => {
    art.style.background = b.dataset.swatch ?? "";
    swatches.forEach((x) => x.classList.toggle("on", x === b));
  }));
  const bind = (sel: string, prop: string, fmt: (v: number) => string) => {
    const input = root.querySelector<HTMLInputElement>(sel);
    if (!input) return;
    const set = () => {
      art.style.setProperty(prop, fmt(Number(input.value)));
      const pct = ((Number(input.value) - Number(input.min)) / (Number(input.max) - Number(input.min))) * 100;
      input.style.background = `linear-gradient(90deg, #4f6bff ${pct}%, #3a3a3c ${pct}%)`;
    };
    input.addEventListener("input", set);
    set();
  };
  bind("[data-pad]", "--pad", (v) => `${v}%`);
  bind("[data-rad]", "--rad", (v) => `${v}px`);
  bind("[data-shadow]", "--sh", (v) => `${v / 10}`);
}

reveals();
hero();
renames();
safeCopy();
libraries();
editor();
beautify();
