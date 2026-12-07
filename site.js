"use strict";

const preview = document.getElementById("modifier-preview");
preview.addEventListener("change", () => {
  const count = preview.querySelectorAll("input:checked").length;
  document.getElementById("modifier-count").textContent =
    `Выбрано ${count} из 6. Включить их можно в меню игры.`;
});

fetch("https://api.github.com/repos/AfonasGa/r00ms/releases/tags/v26.12.7", { cache: "no-cache" })
  .then((response) => response.ok ? response.json() : null)
  .then((release) => {
    if (!release || release.draft || release.prerelease) return;
    const available = new Set(release.assets.map((asset) => asset.browser_download_url));
    for (const link of document.querySelectorAll("[data-release-asset]")) {
      if (available.has(link.dataset.releaseAsset)) link.href = link.dataset.releaseAsset;
    }
    const status = document.getElementById("release-status");
    status.href = release.html_url;
    status.textContent = "Что вошло в v26.12.7";
  })
  .catch(() => {});
