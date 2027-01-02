// app/html/card.js · draws the shareable card of a player: post (1080 x 1080) or story (1080 x 1920).
// It is not in the page as it is: analysis/14_lock_card.py encrypts it with the password.
// It uses unit(), twinsOf(), question(), DATA and LEAGUES from page.js. LOGO is put here by 14_lock_card.py.
window.drawCard = (function () {
  "use strict";
  // Provisional: to change when the website has an address
  const BRAND = "Twin Twin, by cief sports", LINE = "Find your player\u2019s twin. Website coming soon.";
  const INK = "#0B0E0C", MUTED = "#56605A", RULE = "#B9C4BE", GREEN = "#12C46B", RED = "#FF2D3D", DARK_RED = "#C8102A";
  // Safari ignores the width of the letters in a canvas, so every width of Archivo that the card
  // uses becomes a font of its own ("Archivo 72"), made from the font inside the page
  const WIDTHS = [72, 80, 85, 90, 100];
  const font = (o) => `${o.w || 400} ${o.size}px ${o.f ? `"${o.f} ${o.s || 100}", ${o.f}` : "Inter"}, system-ui, sans-serif`;
  let widthsReady = null;
  function makeWidths() {
    const faces = [];
    for (const sheet of document.styleSheets) {
      let rules = []; try { rules = sheet.cssRules; } catch (e) { /* a sheet from another website */ }
      for (const r of rules) {
        if (r.type !== 5 || !/Archivo/.test(r.style.getPropertyValue("font-family"))) continue;
        for (const s of WIDTHS) faces.push(new FontFace("Archivo " + s, r.style.getPropertyValue("src"),
          { weight: "700 900", stretch: s + "%", unicodeRange: r.style.getPropertyValue("unicode-range") || "U+0-10FFFF" }));
      }
    }
    return Promise.all(faces.map((f) => f.load().then((x) => document.fonts.add(x))));
  }
  const METRICS = { Archivo: [0.878, 0.21], Inter: [0.96875, 0.2412] };
  const logo = new Image();
  const logoReady = new Promise((ok, no) => { logo.onload = ok; logo.onerror = no; });
  logo.src = "data:image/svg+xml;base64," + LOGO;

  return async function (i, story) {
    const me = unit(i), list = twinsOf(i).map(([k, sim]) => ({ tw: unit(k), sim })), best = list.length ? Math.max(...list.map((t) => t.sim)) : 0;
    const person = (u) => DATA.people[u.person][0];
    const H = story ? 1920 : 1080, W = 1080, L = 56, R = W - 56, canvas = document.createElement("canvas");
    canvas.width = W * 2; canvas.height = H * 2;
    const c = canvas.getContext("2d");
    c.scale(2, 2); c.fillStyle = "#FFF"; c.fillRect(0, 0, W, H);
    // Every letter that will be drawn, so that the browser brings the fonts first
    const letters = [me.first, me.surname, me.team[0], ...list.flatMap((t) => [person(t.tw), t.tw.team[0]])].join("") + "AZaz09%,-";
    await (widthsReady ??= makeWidths());
    await Promise.all([logoReady, ...["400 20px Inter", "600 20px Inter", "700 20px Inter", "800 20px Archivo"].map((x) => document.fonts.load(x, letters + letters.toUpperCase()))]);

    const set = (o) => { c.font = font(o); if ("letterSpacing" in c) c.letterSpacing = (o.ls || 0) * o.size + "px"; };
    const width = (t, o) => { set(o); return c.measureText(t).width; };
    // `y` is the top of the line and `lh` its height, as in CSS
    function text(t, x, y, lh, o) {
      const m = METRICS[o.f || "Inter"], w = width(t, o);
      c.save(); c.fillStyle = o.color || INK; c.textBaseline = "alphabetic";
      c.translate(o.right ? x - w : x, y + lh / 2 + (m[0] - m[1]) / 2 * o.size); c.fillText(t, 0, 0); c.restore();
      return w;
    }
    const fit = (t, o, room) => { const w = width(t, o); return w > room ? { ...o, size: o.size * room / w } : o; };
    function jerseyAt(u, x, y, w) {
      const [, base, second, pattern, ink] = u.team, S = DATA.shapes, tee = pattern === "tee", edge = pattern === "top" ? base : second;
      const fill = (d, col, a) => { if (!d) return; c.globalAlpha = a || 1; c.fillStyle = col; c.fill(new Path2D(d)); c.globalAlpha = 1; };
      const line = (d, lw) => { c.globalAlpha = 0.4; c.strokeStyle = INK; c.lineWidth = lw; c.lineJoin = "round"; c.stroke(new Path2D(d)); c.globalAlpha = 1; };
      c.save(); c.translate(x, y); c.scale(w / 64, w / 64);
      fill(S.inside, base); fill(S.inside, INK, 0.38); fill(S.collar, edge); fill(S.collar, INK, 0.22);
      fill(tee ? S.tee : S.outline, base); fill(S.patterns[pattern], second); fill(tee ? S.tee_trim : S.trim, edge);
      line("M23 3Q32 7 41 3", 1.6); line(tee ? S.tee : S.outline, 1.8);
      const o = { f: "Archivo", w: 900, s: 80, size: 31, ls: -0.02 }, n = width(u.number, o);
      c.translate(32 - n / 2, 56); c.lineJoin = "round"; c.lineWidth = 5.5; c.strokeStyle = base; c.strokeText(u.number, 0, 0); c.fillStyle = ink; c.fillText(u.number, 0, 0);
      c.restore();
    }
    const rule = (y, h, col) => { c.fillStyle = col; c.fillRect(L, y, R - L, h); };

    // --- The player ---
    const accent = /[^ -~]/.test(me.surname) ? 0.14 : 0;   // accented capitals need more room above
    const P = story ? { top: 190, f: 46, fl: 50, n: 212, nl: 188, j: 190 } : { top: 40, f: 32, fl: 36, n: 150, nl: 134, j: 208 };
    let y = P.top;
    text(me.first.toUpperCase(), L, y, P.fl, { f: "Archivo", w: 700, size: P.f }); y += P.fl;
    const big = fit(me.surname.toUpperCase(), { f: "Archivo", w: 900, s: 72, size: P.n, ls: -0.02 }, story ? R - L + 8 : R - L - P.j - 24);
    y += accent * big.size;
    text(me.surname.toUpperCase(), L - big.size * 0.04, y, P.nl, big); y += P.nl;
    const where = `${LEAGUES[me.league]}, ${me.team[0]}`, badge = (x, yy, size, h) => {
      const o = { f: "Archivo", w: 900, s: 90, size }, w = width(me.season, o);
      c.fillStyle = GREEN; c.fillRect(x, yy, w + 28, h); text(me.season, x + 14, yy, h, o); return w + 28;
    };
    if (story) {
      y += 22; jerseyAt(me, L, y, P.j);
      badge(L + P.j + 40, y + 31, 78, 90);
      text(where, L + P.j + 40, y + 137, 46, fit(where, { w: 600, size: 38 }, R - L - P.j - 40)); y += 214 + 28;
    } else {
      jerseyAt(me, R - P.j, P.top, P.j);
      y += 12; const w = badge(L, y, 50, 60);
      text(where, L + w + 22, y, 60, fit(where, { w: 600, size: 27 }, R - P.j - 24 - L - w - 22)); y += 60 + 20;
    }
    // --- His twins ---
    rule(y, 9, GREEN); y += 9 + (story ? 18 : 10);
    const q = story ? 46 : 33;
    text(question(i), L, y, q * 1.2, fit(question(i), { f: "Archivo", w: 800, s: 90, size: q }, R - L)); y += q * 1.2 + (story ? 18 : 10);
    const S = story ? { g: 28, ht: 160, hr: 82, jc: 108, jt: 106, jr: 60, tag: 26, nt: 58, nr: 38, mt: 30, mr: 27, pt: 118, pr: 60 }
      : { g: 22, ht: 118, hr: 58, jc: 84, jt: 78, jr: 43, tag: 19, nt: 44, nr: 30, mt: 23, mr: 22, pt: 90, pr: 44 };
    const foot = story ? 1736 - 156 : 1044 - 120, room = foot - 14 - y;
    const ties = list.filter((t) => t.sim === best).length, large = ties <= 3;   // many ties: all in small rows
    const tall = list.reduce((a, t) => a + (large && t.sim === best ? S.ht : S.hr), 0), k = Math.min(1, room / tall);
    list.forEach((t) => {
      const top = t.sim === best, on = top && large, h = (on ? S.ht : S.hr) * k, j = (on ? S.jt : S.jr) * Math.min(1, k * 1.03), x = L + S.jc + S.g;
      rule(y, 2, RULE);
      jerseyAt(t.tw, L + (S.jc - j) / 2, y + 1 + (h - j * 72 / 64) / 2, j);
      const pw = text(t.sim + "%", R, y + 1, h, { f: "Archivo", w: 900, s: 72, size: (on ? S.pt : S.pr) * k, ls: -0.02, color: top ? RED : INK, right: true });
      const space = R - pw - 24 - x, info = `${t.tw.season}, ${t.tw.team[0]}`, name = person(t.tw);
      if (on) {
        const a = S.tag * 1.25 * k, b = S.nt * 1.1 * k, d = S.mt * 1.3 * k; let yy = y + 1 + (h - a - b - d) / 2;
        text(ties > 1 ? "Tied for closest twin" : "Closest twin", x, yy, a, { w: 700, size: S.tag * k, color: DARK_RED }); yy += a;
        text(name, x, yy, b, fit(name, { f: "Archivo", w: 800, s: 85, size: S.nt * k }, space)); yy += b;
        text(info, x, yy, d, { size: S.mt * k, color: MUTED });
      } else {
        const o1 = { f: "Archivo", w: 800, s: 85, size: S.nr * k }, o2 = { size: S.mr * k, color: MUTED }, all = width(name, o1) + 18 + width(info, o2), z = Math.min(1, space / all);
        o1.size *= z; o2.size *= z;
        const w = text(name, x, y + 1, h, o1); text(info, x + w + 18 * z, y + 2, h, o2);
      }
      y += h;
    });
    rule(y, 2, RULE);
    // --- cief ---
    const lw = story ? 128 : 98, lh = lw * 990 / 810, F = story ? [40, 27, 22] : [31, 21, 17], bottom = story ? 1736 : 1044;
    c.drawImage(logo, R - lw, bottom - lh, lw, lh);
    const lines = [[BRAND, { f: "Archivo", w: 800, s: 90, size: F[0] }, 1.2], [LINE, { w: 600, size: F[1], color: "#075E36" }, 1.5],
      [`100% is identical, 50% is a typical pair. Data: acb.com and EuroLeague, ${DATA.updated}`, { size: F[2], color: MUTED }, 1.5]];
    let yy = bottom - lines.reduce((a, l) => a + l[1].size * l[2], 0);
    lines.forEach(([t, o, m]) => { text(t, L, yy, o.size * m, fit(t, o, R - lw - 40 - L)); yy += o.size * m; });
    return canvas;
  };
})();
