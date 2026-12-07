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
    const frag = document.createDocumentFragment();
    const groups = [];
    const seen = new Map();
    apps.forEach((app) => {
      const cat = String(app.category || "其他").trim() || "其他";
      if (!seen.has(cat)) {
        seen.set(cat, []);
        groups.push(cat);
      }
      seen.get(cat).push(app);
    });

    groups.forEach((cat) => {
      const section = document.createElement("section");
      section.className = "cat";
      const h = document.createElement("h2");
      h.className = "cat-label";
      h.textContent = cat;
      section.appendChild(h);
      const list = document.createElement("div");
      list.className = "cat-list";
      seen.get(cat).forEach((app) => {
        const a = document.createElement("a");
        a.className = "app" + (app.badge ? " has-badge" : "");
        a.href = "./" + (app.path || (app.id + "/"));
        const badge = app.badge
          ? '<span class="badge">' + escapeHtml(app.badge) + "</span>"
          : "";
        a.innerHTML =
          '<div class="title">' + escapeHtml(app.title || app.id || "untitled") + badge + "</div>" +
          '<p class="desc">' + escapeHtml(app.description || "穩定入口跳板") + "</p>" +
          '<div class="meta" data-ver="' + escapeHtml(app.version || "") + '">' +
            escapeHtml(app.version ? "v." + app.version : "入口") +
          "</div>";
        list.appendChild(a);
      });
      section.appendChild(list);
      frag.appendChild(section);
    });
    grid.appendChild(frag);
  } catch (e) {
    status.textContent = "無法載入應用目錄。";
    status.className = "err";
    console.error(e);
  }

  function escapeHtml(s) {
    return String(s)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }
})();
