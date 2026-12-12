// Utilitários das telas. Segurança (SDD §14.8): todo dado vai para a página via textContent
// (nunca como HTML) e o token fica em sessionStorage, que some ao fechar a aba.
"use strict";

const Orbita = (() => {
  // h("tag.classe", {atributos}, ...filhos): cria elemento; strings viram nós de texto.
  function h(spec, attrs = {}, ...children) {
    const [tag, ...classes] = spec.split(".");
    const node = document.createElement(tag || "div");
    if (classes.length) node.className = classes.join(" ");
    for (const [k, v] of Object.entries(attrs || {})) {
      if (v === undefined || v === null || v === false) continue;
      if (k.startsWith("on") && typeof v === "function") node.addEventListener(k.slice(2), v);
      else if (k === "value") node.value = v;
      else node.setAttribute(k, v === true ? "" : String(v));
    }
    for (const c of children.flat()) {
      if (c === null || c === undefined || c === false) continue;
      node.append(c instanceof Node ? c : document.createTextNode(String(c)));
    }
    return node;
  }

  function mount(target, ...nodes) { target.replaceChildren(...nodes.flat().filter((n) => n !== null && n !== undefined && n !== false)); }

  function table(headers, rows) {
    return h("table", {}, h("thead", {}, h("tr", {}, headers.map((x) => h("th", {}, x)))),
      h("tbody", {}, rows.length ? rows : [h("tr", {}, h("td.muted", { colspan: headers.length }, "Nada por aqui ainda."))]));
  }

  function pill(text) { return h(`span.pill.${String(text).replace(/[^a-z_]/gi, "")}`, {}, text); }

  function formData(form) {
    const out = {};
    for (const [k, v] of new FormData(form).entries()) if (v !== "") out[k] = v;
    return out;
  }

  function client(storageKey, onUnauthorized) {
    return {
      get token() { return sessionStorage.getItem(storageKey); },
      set token(v) { v ? sessionStorage.setItem(storageKey, v) : sessionStorage.removeItem(storageKey); },
      async call(method, path, body, token = this.token) {
        const res = await fetch(path, {
          method,
          headers: { "Content-Type": "application/json", Accept: "application/json", Authorization: `Bearer ${token || ""}` },
          body: body ? JSON.stringify(body) : undefined,
          credentials: "omit",
          cache: "no-store",
        });
        const data = res.status === 204 ? null : await res.json().catch(() => null);
        if (res.status === 401 && onUnauthorized) onUnauthorized();
        if (!res.ok) throw Object.assign(new Error(data?.error?.message || `Erro ${res.status}`), { status: res.status, data });
        return data;
      },
    };
  }

  function flash(box, text, kind = "ok") {
    mount(box, h(`div.msg.${kind}`, { role: kind === "err" ? "alert" : "status" }, text));
  }

  return { h, mount, table, pill, formData, client, flash };
})();
