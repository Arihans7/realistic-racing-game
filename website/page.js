// The game zip: a fast copy on Vercel Blob, and a backup on GitHub.
// The free plan covers about 30 downloads a month. Past that, Vercel blocks the fast copy for 30 days and the buttons use the backup.
const FAST_URL = "https://fzo387yovifq6iag.public.blob.vercel-storage.com/v1.1.0/RealisticRacingGame-Windows.zip";
const BACKUP_URL = "https://github.com/Arihans7/realistic-racing-game/releases/download/v1.1.0/RealisticRacingGame-Windows.zip";

function setDownload(url) {
  for (const a of document.querySelectorAll("[data-download]")) a.href = url;
}
setDownload(FAST_URL);
fetch(FAST_URL, { method: "HEAD" }).then((r) => { if (!r.ok) setDownload(BACKUP_URL); }, () => setDownload(BACKUP_URL));

// T steps through the weather, as in the game.
const weathers = [...document.querySelectorAll("input[name=weather]")];
addEventListener("keydown", (e) => {
  if (e.key.toLowerCase() !== "t" || e.ctrlKey || e.metaKey || e.altKey || e.repeat) return;
  weathers[(weathers.findIndex((w) => w.checked) + 1) % weathers.length].checked = true;
});
