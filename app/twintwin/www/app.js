// app/twintwin/www/app.js · opening and closing, season buttons and long surnames.
// The whole card is already on the page, so nothing here waits for the server.
document.addEventListener("click", function (e) {
  var fold = e.target.closest(".fold-button");
  if (fold) {
    var box = fold.parentElement, open = !box.classList.contains("open");
    // One open block at a time in each list, as in the design
    box.parentElement.querySelectorAll(":scope > .fold.open").forEach(function (x) { toggle(x, false); });
    toggle(box, open);
    return;
  }
  var tab = e.target.closest(".season-tab");
  if (tab) Shiny.setInputValue("unit", tab.dataset.unit, { priority: "event" });
});

function toggle(box, open) {
  box.classList.toggle("open", open);
  box.querySelector(":scope > .fold-button").setAttribute("aria-expanded", open);
  if (!open) box.querySelectorAll(".fold.open").forEach(function (x) { toggle(x, false); });
}

// Long surnames get smaller until they fit on one line
function fitSurname() {
  document.querySelectorAll(".surname").forEach(function (s) {
    s.style.fontSize = "";
    var size = parseFloat(getComputedStyle(s).fontSize), room = s.parentElement.clientWidth;
    if (s.scrollWidth > room) s.style.fontSize = Math.floor(size * room / s.scrollWidth) + "px";
  });
}
window.addEventListener("resize", fitSurname);
if (document.fonts) document.fonts.ready.then(fitSurname);
$(document).on("shiny:value", function (e) {
  if (e.name === "card") setTimeout(function () {
    fitSurname();
    if (document.fonts) document.fonts.ready.then(fitSurname);
  }, 0);
});
