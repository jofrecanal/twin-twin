// app/html/page.js · Twin Twin in one HTML file, without R (built by analysis/13_app_html.R).
// Same page as app/twintwin/app.R. DATA is written in the file by the R script:
//   teams   [name, base, second, pattern, number colour]
//   people  [name, last teams, other spellings]
//   units   [id, person, first, surname, league (0 EuroLeague, 1 ACB), season, team, number, PIR, 18 percentiles,
//            [position, age, height, 22 season stats (order in jersey.js)]]
//   so_far, updated   the season in progress and the day of its data
//   twins   for each unit: [unit, similarity, 6 similarities by dimension]; none if he has not played enough yet
//   engine  for each unit: [position group, height, 18 z-scores x 100]; scale: median distances (06_twins.R)
"use strict";
const LEAGUES = ["EuroLeague", "ACB"];
const $id = (x) => document.getElementById(x);
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
// For the search: no accents, apostrophes or full stops, and a hyphen is a space (O'Neale = oneale, J.J. = jj)
const plain = (s) => s.normalize("NFD").replace(/[\u0300-\u036f'\u2019\u2018\u00b4`.]/g, "").replace(/-/g, " ").toLowerCase();
const unit = (i) => { const u = DATA.units[i]; return { id: u[0], person: u[1], first: u[2], surname: u[3], league: u[4], season: u[5], team: DATA.teams[u[6]], number: u[7], pir: u[8], v: u[9], box: u[10] }; };
const seasonsOf = DATA.people.map(() => []);
DATA.units.forEach((u, i) => seasonsOf[u[1]].push(i));   // already sorted, latest first
// A player opens at his latest season with twins or, if he has none yet, at the one in progress
const opening = (p) => seasonsOf[p].find((i) => DATA.twins[i].length) ?? seasonsOf[p][0];
let current = -1;   // nobody yet
let own = false, when = "";   // where to look: his own league or the other one; one season or any ("")

// --- Card ---
function jersey(u, width) {
  const [team, base, second, pattern, ink] = u.team, S = DATA.shapes, p = S.patterns[pattern];
  const tee = pattern === "tee", outline = tee ? S.tee : S.outline, trim = pattern === "top" ? base : second;
  return `<svg class="jersey" role="img" aria-label="${u.number !== "" ? "Number " + u.number + ", " : ""}${esc(team)}" width="${width}" height="${Math.round(width * 72 / 64)}" viewBox="0 0 64 72">
    <path d="${S.inside}" fill="${base}"></path><path d="${S.inside}" fill="#0B0E0C" fill-opacity="0.38"></path><path d="${S.collar}" fill="${trim}"></path><path d="${S.collar}" fill="#0B0E0C" fill-opacity="0.22"></path>
    <path d="${outline}" fill="${base}"></path>${p ? `<path d="${p}" fill="${second}"></path>` : ""}<path d="${tee ? S.tee_trim : S.trim}" fill="${trim}"></path>
    <path d="M23 3Q32 7 41 3" fill="none" stroke="#0B0E0C" stroke-opacity="0.4" stroke-width="1.6"></path>
    <path d="${outline}" fill="none" stroke="#0B0E0C" stroke-opacity="0.4" stroke-width="1.8" stroke-linejoin="round"></path>
    <text x="32" y="56" text-anchor="middle" fill="${ink}" stroke="${base}">${esc(u.number)}</text></svg>`;
}
// The jersey as a button: jersey.js opens it with the facts and stats of that season
function jerseyButton(u, width) {
  const [team, base, second, pattern, ink] = u.team, [pos, age, height, ...s] = u.box;
  const player = { first: u.first, surname: u.surname, season: u.season, team, league: LEAGUES[u.league], number: u.number, base, second, pattern, ink, pos, age, height, s };
  return `<button type="button" class="jersey-button" aria-haspopup="dialog" aria-label="See ${esc(DATA.people[u.person][0])}${u.number !== "" ? ", number " + u.number : ""}, ${u.season}" data-player="${esc(JSON.stringify(player))}">${jersey(u, width)}</button>`;
}
// before: something next to the button, such as the jersey, that opens on its own
const fold = (cls, head, body, before) => `<div class="fold ${cls}">${before ? `<div class="fold-row">${before}` : ""}<button type="button" class="tap fold-button" aria-expanded="false">${head}</button>${before ? "</div>" : ""}<div class="fold-body"><div class="fold-inner">${body}</div></div></div>`;
const CHEVRON = '<svg class="chevron" aria-hidden="true" viewBox="0 0 18 18"><path d="M4 7l5 5 5-5"></path></svg>';

function dimension(d, sim, me, tw) {
  const stats = d.stats.map(([label, k, real]) => `<div class="stat"><div class="stat-text"><span>${label}</span><span class="stat-values"><span class="green">${real ? me.pir.toFixed(1) : me.v[k]}</span> / <span class="red">${real ? tw.pir.toFixed(1) : tw.v[k]}</span></span></div>
    <div class="track" aria-hidden="true"><span class="dot" style="left:${me.v[k]}%"></span><span class="ring" style="left:${tw.v[k]}%"></span></div></div>`).join("");
  return fold("dimension", `<span class="dimension-name">${d.name}</span><span class="dimension-pct">${sim}%</span>${CHEVRON}`,
    `<div class="legend"><span><span class="key-dot"></span>${esc(me.surname)} ${me.season}</span><span><span class="key-ring"></span>${esc(tw.surname)} ${tw.season}</span></div>${stats}`);
}

function hero(i) {
  const me = unit(i);
  return `<div class="hero"><h1><span class="first">${esc(me.first)}</span><span class="surname${/[^ -~]/.test(me.surname) ? " accented" : ""}">${esc(me.surname)}</span></h1>
    <div class="hero-team">${jerseyButton(me, 96)}<div><span class="season">${me.season}</span><span class="league">${LEAGUES[me.league]}<br>${esc(me.team[0])}</span>${me.season === DATA.so_far ? `<span class="games">So far: ${me.box[3]} ${me.box[3] === 1 ? "game" : "games"}</span>` : ""}</div></div></div>`;
}

// --- Where and when to look for twins (D47) ---
// The other league and any season: the list made by analysis/06_twins.R. Any other choice is
// computed here with the same rules: 80% style + 20% level, position and height, each twin once.
const DIM_OF = []; DATA.dimensions.forEach((d, j) => d.stats.forEach(([, k]) => { DIM_OF[k] = j; }));
const LEVEL = DATA.dimensions.length - 1, SEASONS = [...new Set(DATA.units.map((u) => u[5]))].sort().reverse();
function search(i, league, season) {
  const U = DATA.units, E = DATA.engine, a = E[i], person = U[i][1], size = DATA.dimensions.map((d) => d.stats.length), found = [];
  if (!a) return [];
  U.forEach((u, k) => {
    const b = E[k];
    if (!b || u[4] !== league || (season && u[5] !== season) || u[1] === person) return;
    const jump = a[0] === null || b[0] === null ? 0 : Math.abs(a[0] - b[0]), big = Math.max(a[0], b[0]) === 2;
    const h = a[1] === null || b[1] === null ? null : Math.abs(a[1] - b[1]);
    if (jump === 2 || (jump === 1 && big && (h === null || h > 4))) return;   // guard and big; forward and big
    const dims = size.map(() => 0);
    for (let v = 0; v < DIM_OF.length; v++) { const x = (a[v + 2] - b[v + 2]) / 100; dims[DIM_OF[v]] += x * x / size[DIM_OF[v]]; }
    const style = Math.sqrt(dims.reduce((t, x, j) => (j === LEVEL ? t : t + x), 0) / LEVEL);
    found.push({ k, h: h || 0, d: 0.8 * style + 0.2 * Math.sqrt(dims[LEVEL]), dims, who: u[1] });
  });
  // Height within 7 cm; 5 cm more at a time if there are fewer than 7 different players
  let near = [];
  for (let gap = 7; gap <= 57; gap += 5) { near = found.filter((x) => x.h <= gap); if (new Set(near.map((x) => x.who)).size >= 7) break; }
  const seen = new Set(), pct = (d, m) => Math.floor(Math.max(0, 100 - 50 * d / m) + 0.5);
  return near.sort((x, y) => x.d - y.d).filter((x) => !seen.has(x.who) && seen.add(x.who)).slice(0, 7)
    .map((x) => [x.k, pct(x.d, DATA.scale[0]), x.dims.map((d, j) => pct(Math.sqrt(d), DATA.scale[j + 1]))]);
}
const target = (i) => (own ? DATA.units[i][4] : 1 - DATA.units[i][4]);
const twinsOf = (i) => (!own && !when ? DATA.twins[i] : search(i, target(i), when));
const question = (i) => `Who ${when === DATA.so_far ? "plays" : "played"} like that in the ${LEAGUES[target(i)]}${when ? ` in ${when}` : ""}?`;
function lookIn(i) {
  const button = (l) => `<button type="button" class="tap look-league" data-league="${l}" aria-pressed="${l === target(i)}">${LEAGUES[l]}</button>`;
  return `<div class="look" role="group" aria-label="Look for his twins in"><span class="look-name">Look for his twins in</span><div class="look-row">${button(0)}${button(1)}
    <label class="look-season"><span aria-hidden="true">${when || "Any season"}</span><svg aria-hidden="true" viewBox="0 0 18 18"><path d="M4 7l5 5 5-5"></path></svg><select id="look-season" aria-label="Season of the twins"><option value="">Any season</option>${SEASONS.map((x) => `<option${x === when ? " selected" : ""}>${x}</option>`).join("")}</select></label></div></div>`;
}

const source = () => `Data: acb.com and EuroLeague, regular seasons ${DATA.first_season} to ${DATA.last_season}.<br>${DATA.so_far} is still being played. Updated ${DATA.updated}.`;

function twinList(i) {
  // Season in progress: he can be found before he has played enough (D46)
  if (!DATA.twins[i].length) return `<h2>No twins yet<span class="hint">He has to play more first. His twins appear when he reaches 5 games and 15% of his team\u2019s minutes this season.</span></h2><div class="foot">${source()}</div>`;
  const me = unit(i), list = twinsOf(i), best = Math.max(...list.map((t) => t[1]));
  const tied = list.filter((t) => t[1] === best).length > 1;
  const twins = list.map(([k, sim, dims]) => {
    const tw = unit(k), top = sim === best;
    return fold(top ? "twin top" : "twin",
      `<span class="twin-text">${top ? `<span class="tag">${tied ? "Tied for closest twin" : "Closest twin"}</span>` : ""}<span class="twin-name">${esc(DATA.people[tw.person][0])}</span><span class="twin-team">${tw.season}, ${esc(tw.team[0])}</span></span><span class="twin-pct">${sim}%</span>`,
      DATA.dimensions.map((d, j) => dimension(d, dims[j], me, tw)).join(""), jerseyButton(tw, top ? 52 : 42));
  }).join("");
  const LOCK = '<svg aria-hidden="true" width="18" height="20" viewBox="0 0 18 20"><path d="M4.5 9V6a4.5 4.5 0 0 1 9 0v3" fill="none" stroke="currentColor" stroke-width="2.2"></path><path d="M1.5 9h15v10h-15z" fill="currentColor"></path></svg>';
  const card = CARD ? `<button type="button" class="tap card-button">${LOCK}Generate card</button>` : "";
  return `<h2>${question(i).replace(/\d{4}-\d{2}\?/, '<span class="whole">$&</span>')}<span class="hint">Tap a jersey to see the player, or his name to see why they are twins.</span></h2>${lookIn(i)}${twins}${card}
    <div class="foot">100% is identical, 50% is a typical pair of players.<br>${source()}</div>`;
}

// Two steps: the league, then one of his seasons there
function seasons(i) {
  const u = DATA.units, now = u[i], mine = seasonsOf[now[1]], name = esc(DATA.people[now[1]][0]), one = mine.length === 1;
  const choice = (cls, k, label, on) => `<button type="button" class="tap choice ${cls}" data-unit="${k}" aria-pressed="${on}">${label}</button>`;
  // A league button opens the same season there or, if he has none, the latest one
  const leagues = LEAGUES.map((l, k) => {
    const m = mine.filter((x) => u[x][4] === k), same = m.find((x) => u[x][5] === now[5]);
    return m.length ? choice("league-tab", same === undefined ? m[0] : same, l, k === now[4]) : "";
  }).join("");
  const list = mine.filter((x) => u[x][4] === now[4]).map((x) => choice("season-tab", x, u[x][5], x === i)).join("");
  return `<div class="seasons"><p class="seasons-title">${one ? "" : "Choose "}${name}\u2019s season:</p>
    <div class="step" role="group" aria-label="League"><span class="step-name">League</span><div class="leagues">${leagues}</div></div>
    <div class="step" role="group" aria-label="Season"><span class="step-name">Season</span><div class="seasons-list">${list}</div></div>
    <p class="seasons-note">Past seasons when he played very little are not included.</p></div>`;
}

function show(i) {
  if (current < 0 || DATA.units[i][1] !== DATA.units[current][1]) { own = false; when = ""; }   // a new player starts from the usual list
  current = i;
  $id("seasons").innerHTML = seasons(i);
  $id("hero").innerHTML = hero(i);
  $id("twins").innerHTML = twinList(i);
  $id("person").value = DATA.people[DATA.units[i][1]][0];
  document.title = `${DATA.people[DATA.units[i][1]][0]} ${DATA.units[i][5]} \u00b7 Twin Twin`;
  try { history.replaceState(null, "", "#" + DATA.units[i][0]); } catch (e) { /* some browsers refuse it in local files */ }
  fitSurname();
}

// Long surnames get smaller until they fit on one line
function fitSurname() {
  document.querySelectorAll(".surname").forEach((s) => {
    s.style.fontSize = "";
    const size = parseFloat(getComputedStyle(s).fontSize), room = s.parentElement.clientWidth;
    if (s.scrollWidth > room) s.style.fontSize = Math.floor(size * room / s.scrollWidth) + "px";
  });
}

// --- Opening and closing ---
function toggle(box, open) {
  box.classList.toggle("open", open);
  box.querySelector(".fold-button").setAttribute("aria-expanded", open);
  if (!open) box.querySelectorAll(".fold.open").forEach((x) => toggle(x, false));
}
document.addEventListener("click", (e) => {
  const b = e.target.closest(".fold-button"), tab = e.target.closest(".choice"), look = e.target.closest(".look-league");
  if (look) {
    own = +look.dataset.league === DATA.units[current][4];
    $id("twins").innerHTML = twinList(current);
    return document.querySelector('.look-league[aria-pressed="true"]').focus({ preventScroll: true });
  }
  if (b) {
    const box = b.closest(".fold"), open = !box.classList.contains("open");
    box.parentElement.querySelectorAll(":scope > .fold.open").forEach((x) => toggle(x, false));
    toggle(box, open);
  } else if (tab) {
    const kind = tab.classList.contains("league-tab") ? "league-tab" : "season-tab";
    show(+tab.dataset.unit);
    document.querySelector(`.${kind}[aria-pressed="true"]`).focus({ preventScroll: true });
  }
});

document.addEventListener("change", (e) => {
  if (e.target.id !== "look-season") return;
  when = e.target.value;
  $id("twins").innerHTML = twinList(current);
  $id("look-season").focus({ preventScroll: true });
});

// --- Card maker: its code is encrypted in CARD and only the password opens it (14_lock_card.py) ---
let maker = null;   // opened until the page is closed
const bytes = (b64) => Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
async function unlock(password) {
  const C = window.crypto && crypto.subtle;
  if (!C) throw new Error("This browser cannot open the lock here. Try Chrome.");
  const base = await C.importKey("raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"]);
  const keys = new Uint8Array(await C.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt: bytes(CARD.salt), iterations: CARD.rounds }, base, 512));
  const hmac = (k, use) => C.importKey("raw", k, { name: "HMAC", hash: "SHA-256" }, false, [use]);
  const data = bytes(CARD.data);
  if (!await C.verify("HMAC", await hmac(keys.slice(32), "verify"), bytes(CARD.tag), data)) return false;
  const k = await hmac(keys.slice(0, 32), "sign"), blocks = [];
  for (let n = 0; n * 32 < data.length; n++) blocks.push(C.sign("HMAC", k, new Uint8Array([n >>> 24, n >>> 16, n >>> 8, n])));
  (await Promise.all(blocks)).forEach((b, n) => new Uint8Array(b).forEach((x, m) => { if (n * 32 + m < data.length) data[n * 32 + m] ^= x; }));
  const s = document.createElement("script");
  s.textContent = new TextDecoder().decode(data);   // it defines window.drawCard
  document.head.appendChild(s);
  return true;
}
function cardWindow() {
  const i = current, u = unit(i), w = document.createElement("dialog");
  w.className = "card-window"; w.setAttribute("aria-label", "Generate card");
  const end = () => { w.close(); w.remove(); };
  const top = `<div class="card-head"><strong>${esc(DATA.people[u.person][0])}, ${u.season}</strong><button type="button" class="card-close" aria-label="Close">\u00d7</button></div>`;
  function ask() {
    w.innerHTML = top + '<form class="card-form"><label for="card-password">Password</label><input id="card-password" type="password" autocomplete="off"><p class="card-error" role="alert"></p><button type="submit" class="tap card-main">Open</button></form>';
    w.querySelector("form").addEventListener("submit", async (e) => {
      e.preventDefault();
      const b = w.querySelector(".card-main"), err = w.querySelector(".card-error"); b.disabled = true; err.textContent = "";
      try { if (await unlock(w.querySelector("input").value)) { maker = true; return make(false); } err.textContent = "Wrong password"; } catch (x) { err.textContent = x.message; }
      b.disabled = false; w.querySelector("input").select();
    });
  }
  async function make(story) {
    w.innerHTML = top + `<div class="card-kinds"><button type="button" class="tap card-kind" aria-pressed="${!story}">Post</button><button type="button" class="tap card-kind" aria-pressed="${story}">Story</button></div><div class="card-image"><p>Drawing\u2026</p></div>`;
    w.querySelectorAll(".card-kinds button").forEach((b, n) => b.addEventListener("click", () => make(n === 1)));
    const canvas = await window.drawCard(i, story), blob = new Blob([bytes(canvas.toDataURL("image/png").split(",")[1])], { type: "image/png" });   // toBlob can wait for seconds
    if (!w.isConnected || (w.querySelectorAll(".card-kinds button")[1].getAttribute("aria-pressed") === "true") !== story) return;
    const url = URL.createObjectURL(blob), name = `Twin Twin - ${u.surname} ${u.season}${own || when ? ` in ${LEAGUES[target(i)]}${when ? " " + when : ""}` : ""}${story ? " story" : ""}.png`;
    w.querySelector(".card-image").innerHTML = `<img alt="Card of ${esc(DATA.people[u.person][0])}" src="${url}"><a class="tap card-main" download="${esc(name)}" href="${url}">Save image</a>`;
  }
  w.addEventListener("click", (e) => {
    const r = w.getBoundingClientRect(), out = e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom;
    if (e.target.closest(".card-close") || (e.target === w && out)) end();   // the cross, or outside the window
  });
  w.addEventListener("cancel", (e) => { e.preventDefault(); end(); });
  document.body.appendChild(w);
  if (maker) make(false); else ask();
  w.showModal();
}
document.addEventListener("click", (e) => { if (e.target.closest(".card-button")) cardWindow(); });

// --- Search: every word typed must be in the name, with or without accents ---
const index = DATA.people.map((p) => plain(p[0] + " " + p[2]));
const box = $id("person"), menu = $id("options");
let hits = [], on = 0;
function find() {
  const words = plain(box.value).split(/[\s,]+/).filter(Boolean);
  hits = []; index.forEach((t, k) => { if (words.every((w) => t.includes(w))) hits.push(k); });
  on = 0;
  menu.innerHTML = hits.length ? hits.map((k, n) => `<li role="option" id="o${n}" data-n="${n}" aria-selected="${n === 0}"><span>${esc(DATA.people[k][0])}</span><span class="option-teams">${esc(DATA.people[k][1])}</span></li>`).join("") : '<li class="none">No player with that name</li>';
  menu.hidden = false; menu.scrollTop = 0; box.setAttribute("aria-expanded", "true"); mark(0);
}
function mark(n) {
  if (!hits.length) return box.removeAttribute("aria-activedescendant");
  const old = $id("o" + on); if (old) old.setAttribute("aria-selected", "false");
  on = Math.max(0, Math.min(hits.length - 1, n));
  const li = $id("o" + on); li.setAttribute("aria-selected", "true"); box.setAttribute("aria-activedescendant", "o" + on);
  if (li.offsetTop < menu.scrollTop) menu.scrollTop = li.offsetTop;
  else if (li.offsetTop + li.offsetHeight > menu.scrollTop + menu.clientHeight) menu.scrollTop = li.offsetTop + li.offsetHeight - menu.clientHeight;
}
function close() { menu.hidden = true; box.setAttribute("aria-expanded", "false"); box.removeAttribute("aria-activedescendant"); }
function pick(n) { if (!hits.length) return; const p = hits[n]; close(); show(current >= 0 && DATA.units[current][1] === p ? current : opening(p)); box.blur(); }
box.addEventListener("focus", () => { box.value = ""; find(); });
box.addEventListener("click", () => { if (menu.hidden) { box.value = ""; find(); } });
box.addEventListener("input", find);
box.addEventListener("blur", () => { close(); box.value = current < 0 ? "" : DATA.people[DATA.units[current][1]][0]; });
box.addEventListener("keydown", (e) => {
  if (e.key === "ArrowDown") { e.preventDefault(); mark(on + 1); }
  else if (e.key === "ArrowUp") { e.preventDefault(); mark(on - 1); }
  else if (e.key === "Enter") { e.preventDefault(); if (!menu.hidden) pick(on); }
  else if (e.key === "Escape") box.blur();
});
menu.addEventListener("mousedown", (e) => e.preventDefault());   // keep the box open while choosing
menu.addEventListener("click", (e) => { const li = e.target.closest("[data-n]"); if (li) pick(+li.dataset.n); });

// --- Start: the player in the link; without one, only the search ---
function fromLink() { let h = ""; try { h = decodeURIComponent(location.hash.slice(1)); } catch (e) { /* broken link */ } return DATA.units.findIndex((u) => u[0] === h); }
const start = fromLink();
if (start >= 0) show(start);
window.addEventListener("hashchange", () => { const i = fromLink(); if (i >= 0 && i !== current) show(i); });
window.addEventListener("resize", fitSurname);
if (document.fonts) document.fonts.ready.then(fitSurname);
