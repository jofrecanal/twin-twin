// app/twintwin/www/jersey.js · the jersey window (D45), shared by the Shiny app and the HTML app.
// Tapping a jersey (.jersey-button) makes it grow towards the reader with half a turn; its back
// fills the window with the player's facts and stats of that season.
// The button carries them in data-player:
//   first, surname, season, team, league, number, base, second, pattern, ink, pos, age, height,
//   s: [games, minutes, points, rebounds, assists, PIR, 2P made, tried, %, 3P made, tried, %,
//       FT made, tried, %, offensive reb., defensive reb., turnovers, steals, blocks, fouls, drawn]
(function () {
  "use strict";
  var OPEN_MS = 950, CLOSE_MS = 550, current = null;
  function esc(x) {
    return String(x).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; });
  }
  function num(x) { return x === null || x === undefined ? "\u2013" : Number(x).toFixed(1); }
  function pct(x) { return x === null || x === undefined ? "\u2013" : Number(x).toFixed(1) + "%"; }
  function or(x, unit) { return x === null || x === undefined || x === "" ? "\u2013" : esc(x) + (unit || ""); }

  // Black or white, whichever reads better on the colour of the jersey
  function textOn(hex) {
    var l = [1, 3, 5].map(function (i) {
      var v = parseInt(hex.substr(i, 2), 16) / 255;
      return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    });
    l = 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2];
    return 1.05 / (l + 0.05) >= (l + 0.05) / 0.0533 ? "#FFFFFF" : "#0B0E0C";
  }

  // The shoulders are a drawing; the body below is a block that grows with the text
  function shoulders(p, small) {
    var W = small ? 366 : 640, T = small ? 124 : 196, strap = small ? 58 : 162, n1 = small ? 142 : 250, n2 = small ? 224 : 390,
      y = 8, dip = y + (small ? 20 : 34), e = W - strap, c = Math.round(T * 0.74), id = small ? "jw-clip-s" : "jw-clip";
    // "tee": short sleeves, so no armholes. "top": the shoulders are in the second colour
    var tee = p.pattern === "tee", top = p.pattern === "top", fill = top ? p.second : p.base, edge = top ? p.base : p.second, text = top ? p.base : p.ink;
    var neck = "M" + n1 + " " + y + "Q" + W / 2 + " " + dip + " " + n2 + " " + y;
    var shape = "M1.5 " + T + "Q" + (strap + 6) + " " + c + " " + strap + " " + y + "L" + n1 + " " + y + "Q" + W / 2 + " " + dip + " " + n2 + " " + y +
      "L" + e + " " + y + "Q" + (e - 6) + " " + c + " " + (W - 1.5) + " " + T;
    if (tee) shape = "M1.5 " + T + "L1.5 " + c * 0.7 + "Q" + strap * 0.3 + " " + c * 0.25 + " " + strap + " " + y + "L" + n1 + " " + y + "Q" + W / 2 + " " + dip + " " + n2 + " " + y +
      "L" + e + " " + y + "Q" + (W - strap * 0.3) + " " + c * 0.25 + " " + (W - 1.5) + " " + c * 0.7 + "L" + (W - 1.5) + " " + T;
    var trim = tee ? neck : "M" + e + " " + y + "Q" + (e - 6) + " " + c + " " + W + " " + T + "M" + strap + " " + y + "Q" + (strap + 6) + " " + c + " 0 " + T + neck;
    return '<svg class="jw-top" aria-hidden="true" viewBox="0 0 ' + W + " " + T + '"><defs><clipPath id="' + id + '"><path d="' + shape + 'Z"></path></clipPath></defs>' +
      '<path d="' + shape + "L" + (W - 1.5) + " " + (T + 2) + "L1.5 " + (T + 2) + 'Z" fill="' + fill + '"></path>' +
      '<g clip-path="url(#' + id + ')"><path d="' + trim + '" fill="none" stroke="' + edge + '" stroke-width="' + (small ? 14 : 24) + '"></path></g>' +
      '<path d="' + shape + '" fill="none" stroke="#0B0E0C" stroke-opacity="0.35" stroke-width="3"></path>' +
      '<text class="jw-first" x="' + W / 2 + '" y="' + (small ? 46 : 72) + '" fill="' + text + '" font-size="' + (small ? 15 : 24) + '" data-room="' + (small ? 170 : 250) + '">' + esc(p.first) + "</text>" +
      '<text class="jw-surname" x="' + W / 2 + '" y="' + (small ? 91 : 137) + '" fill="' + text + '" font-size="' + (small ? 50 : 74) + '" data-room="' + (small ? 204 : 282) + '">' + esc(p.surname) + "</text></svg>";
  }
  function big(list, cls) {
    return '<dl class="jw-big ' + cls + '">' + list.map(function (x) { return "<div><dt>" + x[0] + "</dt><dd>" + x[1] + "</dd></div>"; }).join("") + "</dl>";
  }
  function back(p, small) {
    var s = p.s;
    var more = [["Two-pointers", num(s[6]) + " / " + num(s[7])], ["Two-point %", pct(s[8])],
      ["Three-pointers", num(s[9]) + " / " + num(s[10])], ["Three-point %", pct(s[11])],
      ["Free throws", num(s[12]) + " / " + num(s[13])], ["Free-throw %", pct(s[14])],
      ["Offensive rebounds", num(s[15])], ["Defensive rebounds", num(s[16])], ["Turnovers", num(s[17])],
      ["Steals", num(s[18])], ["Blocks", num(s[19])], ["Fouls / fouls drawn", num(s[20]) + " / " + num(s[21])]];
    var sides = { stripes: "jw-stripes", sides: "jw-band", tee: "jw-band" }[p.pattern] || "";
    return shoulders(p, small) + '<div class="jw-body ' + sides + '"><div class="jw-hem" aria-hidden="true"></div><div class="jw-text">' +
      '<div class="jw-when"><span class="jw-season">' + esc(p.season) + '</span><span class="jw-team">' + esc(p.team) + ", " + esc(p.league) + "</span></div>" +
      '<dl class="jw-facts"><div><dt>Position</dt><dd>' + or(p.pos) + "</dd></div><div><dt>Age</dt><dd>" + or(p.age) + "</dd></div><div><dt>Height</dt><dd>" + or(p.height, " cm") + "</dd></div><div><dt>Number</dt><dd>" + or(p.number) + "</dd></div></dl>" +
      // The public version only has games and PIR (13_app_html.R)
      (s[1] === null ? '<div class="jw-stats">' + big([["PIR per game", num(s[5])], ["Games", s[0]]], "jw-main jw-two") + "</div></div></div>" :
      '<div class="jw-stats"><span class="jw-per">Per game</span>' + big([["Points", num(s[2])], ["Rebounds", num(s[3])], ["Assists", num(s[4])]], "jw-main") +
      big([["PIR", num(s[5])], ["Minutes", num(s[1])], ["Games", s[0]]], "jw-next") + "</div>" +
      '<dl class="jw-more" hidden>' + more.map(function (x) { return "<div><dt>" + x[0] + "</dt><dd>" + x[1] + "</dd></div>"; }).join("") + "</dl>" +
      '<button type="button" class="jw-toggle" aria-expanded="false">Show full stats</button></div></div>') +
      '<button type="button" class="jw-close" aria-label="Close"><svg aria-hidden="true" width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="#0B0E0C" stroke-width="2.6" stroke-linecap="round"><path d="M4 4l12 12M16 4L4 16"></path></svg></button>';
  }
  // Long names get smaller until they fit between the armholes
  function fitNames(w) {
    w.querySelectorAll("text[data-room]").forEach(function (t) {
      var long = t.getComputedTextLength(), room = +t.dataset.room, size = +t.dataset.size || +t.getAttribute("font-size");
      t.dataset.size = size;
      if (long > room) t.setAttribute("font-size", Math.floor(10 * +t.getAttribute("font-size") * room / long) / 10);
    });
  }
  // Where the tapped jersey is, seen from the open window: the movement starts and ends there
  function aim(w) {
    var fly = w.querySelector(".jw-fly"), from = current.svg.getBoundingClientRect(), to = w.querySelector(".jw-place").getBoundingClientRect();
    fly.style.setProperty("--fx", from.left + from.width / 2 - to.left - to.width / 2 + "px");
    fly.style.setProperty("--fy", from.top - to.top + "px");
    fly.style.setProperty("--fs", from.width / to.width);
  }

  function open(button) {
    if (current) return;
    var p = JSON.parse(button.dataset.player), svg = button.querySelector("svg"), small = window.innerWidth < 700, ink = textOn(p.base);
    var front = svg.cloneNode(true);
    front.removeAttribute("width"); front.removeAttribute("height"); front.removeAttribute("role"); front.removeAttribute("aria-label");
    front.setAttribute("viewBox", p.pattern === "tee" ? "0 2 64 68" : "5 2 54 68");
    var w = document.createElement("dialog");
    w.className = "jw" + (small ? " jw-small" : "");
    w.setAttribute("aria-label", (p.first + " " + p.surname).trim() + ", " + p.season);
    w.innerHTML = '<div class="jw-dim"></div><div class="jw-place"><div class="jw-fly"><div class="jw-turn"><div class="jw-back">' + back(p, small) + '</div><div class="jw-front" aria-hidden="true"></div></div></div></div>';
    w.querySelector(".jw-front").appendChild(front);
    [["--base", p.base], ["--second", p.second], ["--text", ink]].forEach(function (v) { w.style.setProperty(v[0], v[1]); });
    document.body.appendChild(w);
    current = { w: w, svg: svg };
    // The page behind does not move, nor jump when its scrollbar goes away
    var bar = window.innerWidth - document.documentElement.clientWidth;
    document.documentElement.style.overflow = "hidden";
    if (bar > 0) document.documentElement.style.paddingRight = bar + "px";
    w.tabIndex = -1;
    w.showModal();
    w.focus();   // no frame around the first button; Tab goes to it
    fitNames(w);
    if (document.fonts) document.fonts.ready.then(function () { fitNames(w); });
    aim(w);
    w.addEventListener("cancel", function (e) { e.preventDefault(); close(); });   // Esc
    w.addEventListener("click", function (e) {
      if (e.target.closest(".jw-close") || !e.target.closest(".jw-back")) return close();
      var b = e.target.closest(".jw-toggle");
      if (!b) return;
      var more = w.querySelector(".jw-more"), show = more.hidden;
      more.hidden = !show;
      b.setAttribute("aria-expanded", show);
      b.textContent = show ? "Show less" : "Show full stats";
    });
  }
  function close() {
    if (!current || current.closing) return;
    current.closing = true;
    var w = current.w, calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (!current.svg.isConnected) calm = true;
    else aim(w);
    w.classList.add("jw-out");
    setTimeout(function () {
      document.documentElement.style.overflow = "";
      document.documentElement.style.paddingRight = "";
      w.close();
      w.remove();
      current = null;
    }, calm ? 0 : CLOSE_MS - 20);
  }
  document.addEventListener("click", function (e) {
    var b = e.target.closest(".jersey-button");
    if (b) open(b);
  });
})();
