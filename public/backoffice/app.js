// Backoffice da plataforma (SDD §14.8). Consome só /platform/v1; perfis e regras ficam no Gateway.
"use strict";

(() => {
  const { h, mount, table, pill, formData, client, flash } = Orbita;
  const app = document.getElementById("app");
  const api = client("orbita_backoffice_session", () => { api.token = null; sessionStorage.removeItem("orbita_backoffice_op"); renderLogin("Sessão expirada. Entre de novo."); });
  const state = { tab: "geral" };
  const operator = () => JSON.parse(sessionStorage.getItem("orbita_backoffice_op") || "null");
  const isOps = () => operator()?.role === "ops";

  function renderLogin(error) {
    const box = h("div");
    if (error) flash(box, error, "err");
    const form = h("form", { onsubmit: async (e) => {
      e.preventDefault();
      const { key, otp } = formData(form);
      try {
        const r = await api.call("POST", "/platform/v1/sessions", { otp }, key);
        api.token = r.token;
        sessionStorage.setItem("orbita_backoffice_op", JSON.stringify({ ...r.operator, expires_at: r.expires_at }));
        renderApp();
      } catch (err) {
        flash(box, err.status === 429 ? err.message : "Credenciais inválidas.", "err");
      }
    } },
    h("label", {}, "Chave do operador", h("input", { name: "key", type: "password", required: true, autocomplete: "off" })),
    h("label", {}, "Código do app autenticador (MFA)", h("input", { name: "otp", inputmode: "numeric", pattern: "[0-9]{6}", maxlength: "6", required: true, autocomplete: "one-time-code" })),
    h("p", {}, h("button.btn", { type: "submit" }, "Entrar")));
    mount(app, h("div.login.card", {}, h("h2", {}, "Órbita · Backoffice da plataforma"), box, form,
      h("p.muted", {}, "Sessão de 30 minutos. 5 tentativas por minuto.")));
  }

  async function renderApp() {
    const op = operator();
    const tabs = [["geral", "Visão geral"], ["modelos", "Modelos"], ["clientes", "Clientes"], ["auditoria", "Auditoria"]];
    const main = h("main");
    mount(app,
      h("header", {}, h("h1", {}, "Órbita · Backoffice"),
        h("span.who", {}, `${op?.name} (${op?.role}) · sessão até ${new Date(op?.expires_at).toLocaleTimeString("pt-BR")}`),
        h("button.btn.ghost", { type: "button", onclick: async () => {
          try { await api.call("DELETE", "/platform/v1/session"); } catch (_) { /* já expirada */ }
          api.token = null; sessionStorage.removeItem("orbita_backoffice_op"); renderLogin();
        } }, "Sair")),
      h("nav", {}, tabs.map(([id, label]) => h(`button${state.tab === id ? ".on" : ""}`, { type: "button", onclick: () => { state.tab = id; renderApp(); } }, label))),
      main);
    try {
      await ({ geral, modelos, clientes, auditoria })[state.tab](main);
    } catch (err) {
      flash(main, err.message, "err");
    }
  }

  function opsForm(title, fields, onsubmit) {
    if (!isOps()) return null;
    const box = h("div");
    const form = h("form.row", { onsubmit: async (e) => {
      e.preventDefault();
      try { await onsubmit(formData(form), box); } catch (err) { flash(box, err.message, "err"); }
    } }, fields, h("button.btn", { type: "submit" }, title));
    return h("div.card", {}, h("h2", {}, title), box, form);
  }

  function action(label, fn, kind = "ghost") {
    return h(`button.btn.${kind}`, { type: "button", onclick: async () => {
      try { await fn(); } catch (err) { alert(err.message); }
    } }, label);
  }

  async function geral(main) {
    const o = await api.call("GET", "/platform/v1/overview");
    const alerts = o.tenants.flatMap((t) => t.alerts.map((a) => h("tr", {}, h("td", {}, t.name), h("td", {}, a.team), h("td", {}, pill(a.status)), h("td", {}, `${a.used_pct}%`))));
    mount(main,
      h("div.card", {}, h("h2", {}, `Custo do mês ${o.month}: US$ ${o.cost_usd}`),
        table(["Cliente", "Pedidos", "Custo", "Por modelo"], o.tenants.map((t) => h("tr", {},
          h("td", {}, t.name), h("td", {}, String(t.requests)), h("td", {}, `US$ ${t.cost_usd}`),
          h("td.muted", {}, Object.entries(t.by_model).map(([m, c]) => `${m}: US$ ${c}`).join(" · ")))))),
      h("div.card", {}, h("h2", {}, "Alertas de orçamento"), table(["Cliente", "Equipe", "Situação", "Usado"], alerts)));
  }

  async function modelos(main) {
    const list = (await api.call("GET", "/platform/v1/llm_models")).data;
    const result = h("div");
    const rows = list.map((m) => h("tr", {},
      h("td", {}, h("strong", {}, m.display_name), h("div.muted", {}, m.key)), h("td", {}, m.tier), h("td", {}, pill(m.status)),
      h("td", {}, `US$ ${m.price_in_per_1k} / ${m.price_out_per_1k}`), h("td", {}, m.data_region),
      h("td", {}, isOps() ? [
        action("Rodar evals", async () => {
          const r = await api.call("POST", `/platform/v1/llm_models/${m.id}/eval_runs`);
          const failed = r.results.filter((x) => !x.passed);
          mount(result, h(`div.msg.${r.passed ? "ok" : "err"}`, {}, `${m.key}: nota ${(r.score * 100).toFixed(1)}% (mínimo ${(r.min_score * 100).toFixed(0)}%) — ${r.passed ? "aprovado" : "reprovado"}`,
            failed.length ? h("ul", {}, failed.map((f) => h("li", {}, `${f.name}: ${f.failures.join("; ")}`))) : null));
        }), " ",
        m.status !== "active" && m.status !== "deprecated" ? action("Ativar", async () => { await api.call("POST", `/platform/v1/llm_models/${m.id}/activate`); renderApp(); }) : null, " ",
        m.status !== "deprecated" ? action("Desativar", async () => {
          if (confirm(`Desativar ${m.key}? Ele sai do roteamento de todos os clientes.`)) { await api.call("POST", `/platform/v1/llm_models/${m.id}/deprecate`); renderApp(); }
        }, "danger") : null,
      ] : "")));
    mount(main, result,
      h("div.card", {}, h("h2", {}, "Catálogo de modelos"),
        h("p.muted", {}, "Modelo novo entra em teste. Só ativa depois de passar nos evals com a configuração atual; mudar preço, adapter ou nível volta para teste."),
        table(["Modelo", "Nível", "Situação", "Preço por 1 mil tokens", "Região", ""], rows)),
      opsForm("Cadastrar modelo", [
        h("label", {}, "Chave", h("input", { name: "key", required: true, placeholder: "orbita-pro-2" })),
        h("label", {}, "Nome", h("input", { name: "display_name", required: true })),
        h("label", {}, "Adapter", h("select", { name: "adapter" }, h("option", { value: "orbita_pro" }, "orbita_pro"), h("option", { value: "orbita_lite" }, "orbita_lite"))),
        h("label", {}, "Nível", h("select", { name: "tier" }, h("option", { value: "pro" }, "pro"), h("option", { value: "lite" }, "lite"))),
        h("label", {}, "Entrada US$/1k", h("input", { name: "price_in_per_1k", type: "number", step: "0.0001", min: "0", required: true })),
        h("label", {}, "Saída US$/1k", h("input", { name: "price_out_per_1k", type: "number", step: "0.0001", min: "0", required: true })),
        h("label", {}, "Região", h("input", { name: "data_region", value: "br" })),
      ], async (data) => { await api.call("POST", "/platform/v1/llm_models", data); renderApp(); }));
  }

  async function clientes(main) {
    const [tenants, models] = await Promise.all([api.call("GET", "/platform/v1/tenants"), api.call("GET", "/platform/v1/llm_models")]);
    const routable = models.data.filter((m) => m.status !== "deprecated");
    const secret = h("div");

    const tenantCards = tenants.data.map((t) => {
      const grants = h("div", {}, routable.map((m) => {
        const box = h("input", { type: "checkbox", checked: t.models.includes(m.key), disabled: !isOps() });
        box.addEventListener("change", async () => {
          try { await api.call(box.checked ? "PUT" : "DELETE", `/platform/v1/tenants/${t.id}/grants/${m.id}`); }
          catch (err) { box.checked = !box.checked; alert(err.message); }
        });
        return h("label", {}, h("span", {}, box, ` ${m.display_name} `, pill(m.status)));
      }));
      const reason = h("input", { name: "reason", placeholder: "Motivo (ex.: chamado #123)", minlength: "10", required: true });
      const minutes = h("input", { name: "minutes", type: "number", min: "1", max: "30", value: "15" });
      const imp = h("form.row", { onsubmit: async (e) => {
        e.preventDefault();
        try {
          const r = await api.call("POST", `/platform/v1/tenants/${t.id}/impersonations`, { reason: reason.value, minutes: minutes.value });
          mount(secret, h("div.msg.ok", {}, h("strong", {}, `Acesso assistido a ${t.name} até ${new Date(r.expires_at).toLocaleTimeString("pt-BR")}`),
            h("p", {}, "Somente leitura. Cole o token no Painel da empresa (/painel). O cliente vê este acesso na auditoria dele."),
            h("div.secret", {}, r.token)));
        } catch (err) { alert(err.message); }
      } }, h("label", {}, "Acesso assistido", reason), h("label", {}, "Minutos", minutes), h("button.btn.ghost", { type: "submit" }, "Abrir"));
      return h("div.card", {}, h("h2", {}, `${t.name} `, h("span.muted", {}, `(${t.slug}) · ${t.teams_count} equipe(s) · ${t.users_count} pessoa(s)`)),
        h("p.muted", {}, "Plano: modelos concedidos"), grants, imp);
    });

    mount(main, secret, tenantCards,
      opsForm("Criar cliente", [
        h("label", {}, "Empresa", h("input", { name: "name", required: true })),
        h("label", {}, "Slug", h("input", { name: "slug", required: true, pattern: "[a-z0-9-]+" })),
        h("label", {}, "Primeira equipe", h("input", { name: "team_name", required: true })),
        h("label", {}, "Orçamento (US$)", h("input", { name: "budget", type: "number", step: "0.01", min: "0", required: true })),
        h("label", {}, "Admin: nome", h("input", { name: "admin_name", required: true })),
        h("label", {}, "Admin: e-mail", h("input", { name: "admin_email", type: "email", required: true })),
      ], async (d) => {
        const r = await api.call("POST", "/platform/v1/tenants", {
          name: d.name, slug: d.slug, team: { name: d.team_name, monthly_budget_usd: d.budget },
          admin: { name: d.admin_name, email: d.admin_email }, model_ids: routable.filter((m) => m.status === "active").map((m) => m.id),
        });
        await renderApp();
        mount(app.querySelector("main > div"), h("div.msg.ok", {}, h("strong", {}, `Cliente ${r.name} criado. Token do admin:`),
          h("p", {}, "Copie agora: ele não aparece de novo."), h("div.secret", {}, r.admin_api_token)));
      }));
  }

  async function auditoria(main) {
    const logs = await api.call("GET", "/platform/v1/audit_logs?per_page=50");
    mount(main, h("div.card", {}, h("h2", {}, "Auditoria da plataforma (últimos 50 eventos)"),
      table(["Quando", "Ação", "Operador", "Alvo", "Detalhes"], logs.data.map((l) => h("tr", {},
        h("td", {}, new Date(l.occurred_at).toLocaleString("pt-BR")), h("td", {}, l.action), h("td", {}, String(l.operator_id ?? "—")),
        h("td", {}, l.target_type ? `${l.target_type} #${l.target_id}` : ""),
        h("td.muted", {}, Object.entries(l.metadata).map(([k, v]) => `${k}: ${typeof v === "object" ? JSON.stringify(v) : v}`).join(" · ")))))));
  }

  api.token && operator() ? renderApp() : renderLogin();
})();
