"use strict";

const roomLabel = document.getElementById("sim-room");
const title = document.getElementById("sim-title-state");
const description = document.getElementById("sim-description");
const locker = document.getElementById("toggle-locker");
let room = 20;
let hiding = false;
let attack = "";
let timer;
let pointer = null;

function show(heading, text, danger = false) {
  title.textContent = heading;
  description.textContent = text;
  title.parentElement.dataset.alert = String(danger);
}

function finish(heading, text) {
  clearTimeout(timer);
  attack = "";
  pointer = null;
  show(heading, text);
}

document.getElementById("start-a60").addEventListener("click", () => {
  clearTimeout(timer);
  attack = "a60";
  show("A-60 приближается", "Слышен гул. Успей спрятаться в шкаф.", true);
  timer = setTimeout(() => {
    if (hiding) {
      finish("A-60 пролетел мимо", "Теперь можно выйти из шкафа.");
    } else {
      finish("A-60 тебя настиг", "Попробуй снова и спрячься, пока слышен гул.");
    }
  }, 3200);
});

document.getElementById("start-a90").addEventListener("click", (event) => {
  clearTimeout(timer);
  attack = "a90";
  pointer = event.detail ? { x: event.clientX, y: event.clientY } : null;
  show("Стой. A-90 рядом", "На секунду отпусти управление и не двигай указатель.", true);
  timer = setTimeout(() => finish("A-90 ушёл", "Теперь можно двигаться."), 1200);
});

document.addEventListener("pointermove", (event) => {
  if (attack !== "a90") return;
  if (!pointer) {
    pointer = { x: event.clientX, y: event.clientY };
    return;
  }
  if (Math.hypot(event.clientX - pointer.x, event.clientY - pointer.y) > 7) {
    finish("A-90 заметил движение", "Когда появится предупреждение, замри.");
  }
});

document.addEventListener("keydown", (event) => {
  if (attack === "a90" && ["KeyW", "KeyA", "KeyS", "KeyD", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight"].includes(event.code)) {
    finish("A-90 заметил движение", "Когда появится предупреждение, замри.");
  }
});

locker.addEventListener("click", () => {
  hiding = !hiding;
  locker.setAttribute("aria-pressed", String(hiding));
  locker.textContent = hiding ? "Выйти из шкафа" : "Спрятаться";
  if (attack === "a90") {
    finish("A-90 заметил движение", "Пережди его, прежде чем выходить из шкафа.");
  } else if (attack === "a60") {
    show("A-60 приближается", hiding ? "Ты в шкафу. Подожди, пока гул стихнет." : "Ты вышел. Успей спрятаться снова.", true);
  } else {
    show(hiding ? "Ты в шкафу" : "Ты вышел из шкафа", "Можешь попробовать новую встречу.");
  }
});

document.getElementById("next-room").addEventListener("click", () => {
  if (attack === "a90") {
    finish("A-90 заметил движение", "Пережди его, прежде чем открывать дверь.");
  } else if (attack === "a60") {
    show("A-60 приближается", "Оставь дверь и спрячься в шкаф.", true);
  } else if (hiding) {
    show("Ты в шкафу", "Сначала выйди, потом открывай дверь.");
  } else {
    room += 1;
    roomLabel.textContent = "A-" + String(room).padStart(3, "0");
    show("Дверь открыта", "Можно продолжить или вызвать сущность.");
  }
});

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
