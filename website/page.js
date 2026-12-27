// Where the zip file is stored, for example a GitHub release or an itch.io page. Empty: the buttons say "coming soon".
const DOWNLOAD_URL = "https://github.com/Arihans7/realistic-racing-game/releases/download/v1.0.0/RealisticRacingGame-Windows.zip";

for (const a of document.querySelectorAll("[data-download]")) {
  if (DOWNLOAD_URL) { a.href = DOWNLOAD_URL; continue; }
  a.textContent = "Download coming soon";
  a.removeAttribute("href");
  a.setAttribute("aria-disabled", "true");
}

// T steps through the weather, as in the game.
const weathers = [...document.querySelectorAll("input[name=weather]")];
addEventListener("keydown", (e) => {
  if (e.key.toLowerCase() !== "t" || e.ctrlKey || e.metaKey || e.altKey || e.repeat) return;
  weathers[(weathers.findIndex((w) => w.checked) + 1) % weathers.length].checked = true;
});
