// app/html/page.js · Twin Twin in one HTML file, without R (built by analysis/13_app_html.R).
// Same page as app/twintwin/app.R. DATA is written in the file by the R script:
//   teams   [name, base, second, pattern, number colour]
//   people  [name, last teams, other spellings]
//   units   [id, person, first, surname, league (0 EuroLeague, 1 ACB), season, team, number, PIR, 18 percentiles,
//            [position, age, height, 22 season stats (order in jersey.js)]]
//   so_far, updated   the season in progress and the day of its data
//   twins   for each unit: [unit, similarity, 6 similarities by dimension]; none if he has not played enough yet
"use strict";
const LEAGUES = ["EuroLeague", "ACB"];
const $id = (x) => document.getElementById(x);
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const plain = (s) => s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
const unit = (i) => { const u = DATA.units[i]; return { id: u[0], person: u[1], first: u[2], surname: u[3], league: u[4], season: u[5], team: DATA.teams[u[6]], number: u[7], pir: u[8], v: u[9], box: u[10] }; };
const seasonsOf = DATA.people.map(() => []);
DATA.units.forEach((u, i) => seasonsOf[u[1]].push(i));   // already sorted, latest first
// A player opens at his latest season with twins or, if he has none yet, at the one in progress
const opening = (p) => seasonsOf[p].find((i) => DATA.twins[i].length) ?? seasonsOf[p][0];
let current = 0;

// --- Card ---
function jersey(u, width) {
  const [team, base, second, pattern, ink] = u.team, p = DATA.shapes.patterns[pattern];
  return `<svg class="jersey" role="img" aria-label="${u.number !== "" ? "Number " + u.number + ", " : ""}${esc(team)}" width="${width}" height="${Math.round(width * 72 / 64)}" viewBox="0 0 64 72">
    <path d="${DATA.shapes.inside}" fill="${base}"></path><path d="${DATA.shapes.inside}" fill="#0B0E0C" fill-opacity="0.38"></path><path d="${DATA.shapes.collar}" fill="${second}"></path><path d="${DATA.shapes.collar}" fill="#0B0E0C" fill-opacity="0.22"></path>
    <path d="${DATA.shapes.outline}" fill="${base}"></path>${p ? `<path d="${p}" fill="${second}"></path>` : ""}<path d="${DATA.shapes.trim}" fill="${second}"></path>
    <path d="M23 3Q32 7 41 3" fill="none" stroke="#0B0E0C" stroke-opacity="0.4" stroke-width="1.6"></path>
    <path d="${DATA.shapes.outline}" fill="none" stroke="#0B0E0C" stroke-opacity="0.4" stroke-width="1.8" stroke-linejoin="round"></path>
    <text x="32" y="56" text-anchor="middle" fill="${ink}" stroke="${base}">${esc(u.number)}</text></svg>`;
}
// The jersey as a button: jersey.js opens it with the facts and stats of that season
function jerseyButton(u, width) {
  const [team, base, second, pattern, ink] = u.team, [pos, age, height, ...s] = u.box;
  const player = { first: u.first, surname: u.surname, season: u.season, team, league: LEAGUES[u.league], number: u.number, base, second, pattern, ink, pos, age, height, s };
  return `<button type="button" class="jersey-button" aria-haspopup="dialog" aria-label="See ${esc(DATA.people[u.person][0])}, ${u.season}" data-player="${esc(JSON.stringify(player))}">${jersey(u, width)}</button>`;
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

const source = () => `Data: acb.com and Euroleague, regular seasons ${DATA.first_season} to ${DATA.last_season}.<br>${DATA.so_far} is still being played. Updated ${DATA.updated}.`;

function twinList(i) {
  // Season in progress: he can be found before he has played enough (D46)
  if (!DATA.twins[i].length) return `<h2>No twins yet<span class="hint">He has to play more first. His twins appear when he reaches 5 games and 15% of his team\u2019s minutes this season.</span></h2><div class="foot">${source()}</div>`;
  const me = unit(i), list = DATA.twins[i], best = Math.max(...list.map((t) => t[1]));
  const tied = list.filter((t) => t[1] === best).length > 1;
  const twins = list.map(([k, sim, dims]) => {
    const tw = unit(k), top = sim === best;
    return fold(top ? "twin top" : "twin",
      `<span class="twin-text">${top ? `<span class="tag">${tied ? "Tied for closest twin" : "Closest twin"}</span>` : ""}<span class="twin-name">${esc(DATA.people[tw.person][0])}</span><span class="twin-team">${tw.season}, ${esc(tw.team[0])}</span></span><span class="twin-pct">${sim}%</span>`,
      DATA.dimensions.map((d, j) => dimension(d, dims[j], me, tw)).join(""), jerseyButton(tw, top ? 52 : 42));
  }).join("");
  return `<h2>Who played like that in the ${LEAGUES[1 - me.league]}?<span class="hint">Tap a jersey to see the player, or his name to see why they are twins.</span></h2>${twins}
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
  return `<div class="seasons"><p class="seasons-title">${!one ? `Choose when to see ${name}\u2019s twins:` : DATA.twins[i].length ? `You can see ${name}\u2019s twins for this season:` : `${name}, this season:`}</p>
    <div class="step" role="group" aria-label="League"><span class="step-name">League</span><div class="leagues">${leagues}</div></div>
    <div class="step" role="group" aria-label="Season"><span class="step-name">Season</span><div class="seasons-list">${list}</div></div>
    <p class="seasons-note">Past seasons when he played very little are not included.</p></div>`;
}

function show(i) {
  current = i;
  $id("seasons").innerHTML = seasons(i);
  $id("hero").innerHTML = hero(i);
  $id("twins").innerHTML = twinList(i);
  $id("person").value = DATA.people[DATA.units[i][1]][0];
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
  const b = e.target.closest(".fold-button"), tab = e.target.closest(".choice");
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
function pick(n) { if (!hits.length) return; const p = hits[n]; close(); show(DATA.units[current][1] === p ? current : opening(p)); box.blur(); }
box.addEventListener("focus", () => { box.value = ""; find(); });
box.addEventListener("click", () => { if (menu.hidden) { box.value = ""; find(); } });
box.addEventListener("input", find);
box.addEventListener("blur", () => { close(); box.value = DATA.people[DATA.units[current][1]][0]; });
box.addEventListener("keydown", (e) => {
  if (e.key === "ArrowDown") { e.preventDefault(); mark(on + 1); }
  else if (e.key === "ArrowUp") { e.preventDefault(); mark(on - 1); }
  else if (e.key === "Enter") { e.preventDefault(); if (!menu.hidden) pick(on); }
  else if (e.key === "Escape") box.blur();
});
menu.addEventListener("mousedown", (e) => e.preventDefault());   // keep the box open while choosing
menu.addEventListener("click", (e) => { const li = e.target.closest("[data-n]"); if (li) pick(+li.dataset.n); });

// --- Start: the player in the link, or Campazzo ---
function fromLink() { let h = ""; try { h = decodeURIComponent(location.hash.slice(1)); } catch (e) { /* broken link */ } return DATA.units.findIndex((u) => u[0] === h); }
const start = fromLink();
show(start >= 0 ? start : Math.max(0, DATA.units.findIndex((u) => u[0] === "EUR_005928|2025-26")));
window.addEventListener("hashchange", () => { const i = fromLink(); if (i >= 0 && i !== current) show(i); });
window.addEventListener("resize", fitSurname);
if (document.fonts) document.fonts.ready.then(fitSurname);
