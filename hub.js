(async function () {
  const grid = document.getElementById("apps");
  const status = document.getElementById("status");
  try {
    const res = await fetch("./catalog.json", { cache: "no-store" });
    if (!res.ok) throw new Error("catalog HTTP " + res.status);
    const apps = await res.json();
    if (!Array.isArray(apps) || apps.length === 0) {
      status.textContent = "尚無應用。";
      status.className = "empty";
      return;
    }
    status.remove();
    const PLAY = ["播放"];
    const wipLast = (list) => [...list.filter((app) => app.badge !== "開發中"), ...list.filter((app) => app.badge === "開發中")];
    const tools = wipLast(apps.filter((app) => !PLAY.includes(app.category)));
    const play = wipLast(apps.filter((app) => PLAY.includes(app.category)));
    grid.appendChild(build(tools));
    if (play.length) {
      const playGrid = document.createElement("div");
      playGrid.className = "grid grid-gap play";
      playGrid.appendChild(build(play));
      grid.after(playGrid);
    }
  } catch (e) {
    status.textContent = "無法載入應用目錄。";
    status.className = "err";
    console.error(e);
  }

  function build(list) {
    const frag = document.createDocumentFragment();
    list.forEach((app) => {
      const wip = app.badge === "開發中";
      const a = document.createElement(wip ? "div" : "a");
      a.className = "app" + (app.badge ? " has-badge" : "") + (wip ? " wip" : "");
      if (wip) a.setAttribute("aria-disabled", "true");
      else a.href = "./" + (app.path || (app.id + "/"));
      const badge = app.badge
        ? '<span class="badge">' + escapeHtml(app.badge) + "</span>"
        : "";
      a.innerHTML =
        '<div class="title">' + escapeHtml(app.title || app.id || "untitled") + badge + "</div>" +
        '<p class="desc">' + escapeHtml(app.description || "穩定入口跳板") + "</p>" +
        '<div class="meta" data-ver="' + escapeHtml(app.version || "") + '">' +
          escapeHtml(app.version ? "v." + app.version : "入口") +
        "</div>";
      frag.appendChild(a);
    });
    return frag;
  }

  function escapeHtml(s) {
    return String(s)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }
})();
