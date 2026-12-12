// Painel do admin da empresa (SDD §14.8). Consome só /v1 e /v1/admin; as regras ficam no Gateway.
"use strict";

(() => {
  const { h, mount, table, pill, formData, client, flash } = Orbita;
  const app = document.getElementById("app");
  const api = client("orbita_painel_token", () => { api.token = null; renderLogin("Sessão encerrada ou token inválido."); });
  const state = { tab: "equipes", teams: [], users: [], models: [] };
  const readOnly = () => (api.token || "").startsWith("imp_");

  function renderLogin(error) {
    const box = h("div");
    if (error) flash(box, error, "err");
    const form = h("form", { onsubmit: async (e) => {
      e.preventDefault();
      const token = formData(form).token;
      try {
        await api.call("GET", "/v1/admin/teams", null, token);
        api.token = token;
        renderApp();
      } catch (err) {
        flash(box, err.status === 403 ? "Este token não é de um admin da empresa." : "Token inválido.", "err");
      }
    } },
    h("label", {}, "Token de admin (ou de acesso assistido)", h("input", { name: "token", type: "password", required: true, autocomplete: "off" })),
    h("p", {}, h("button.btn", { type: "submit" }, "Entrar")));
    mount(app, h("div.login.card", {}, h("h2", {}, "Órbita · Painel da empresa"), box, form,
      h("p.muted", {}, "O token fica só nesta aba e some quando ela é fechada.")));
  }

  async function renderApp() {
    const tabs = [["equipes", "Equipes"], ["usuarios", "Usuários"], ["modelos", "Modelos e políticas"], ["auditoria", "Auditoria"]];
    const main = h("main");
    const nav = h("nav", {}, tabs.map(([id, label]) => h(`button${state.tab === id ? ".on" : ""}`, { type: "button", onclick: () => { state.tab = id; renderApp(); } }, label)));
    mount(app,
      readOnly() ? h("div.banner", { role: "status" }, "Acesso assistido da plataforma: somente leitura, com prazo. Tudo fica registrado na auditoria da empresa.") : null,
      h("header", {}, h("h1", {}, "Órbita · Painel da empresa"), h("span.who", {}, readOnly() ? "Acesso assistido" : "Admin"),
        h("button.btn.ghost", { type: "button", onclick: () => { api.token = null; renderLogin(); } }, "Sair")),
      nav, main);
    try {
      await ({ equipes, usuarios, modelos, auditoria })[state.tab](main);
    } catch (err) {
      flash(main, err.message, "err");
    }
  }

  async function load() {
    const [teams, users, models] = await Promise.all([
      api.call("GET", "/v1/admin/teams"), api.call("GET", "/v1/admin/users"), api.call("GET", "/v1/admin/models"),
    ]);
    Object.assign(state, { teams: teams.data, users: users.data, models: models.data });
  }

  const teamName = (id) => state.teams.find((t) => t.id === id)?.name || "—";
  const userName = (id) => state.users.find((u) => u.id === id)?.name || "—";

  function writeForm(title, fields, onsubmit) {
    if (readOnly()) return null;
    const box = h("div");
    const form = h("form.row", { onsubmit: async (e) => {
      e.preventDefault();
      try { await onsubmit(formData(form), box); } catch (err) { flash(box, err.message, "err"); }
    } }, fields, h("button.btn", { type: "submit" }, title));
    return h("div.card", {}, h("h2", {}, title), box, form);
  }

  async function equipes(main) {
    await load();
    const rows = state.teams.map((t) => h("tr", {},
      h("td", {}, t.name), h("td", {}, `US$ ${t.monthly_budget_usd}`), h("td", {}, `US$ ${t.budget.spent_usd} (${t.budget.used_pct}%)`),
      h("td", {}, pill(t.budget.status)), h("td", {}, `${t.warn_threshold_pct}%`), h("td", {}, String(t.users_count)),
      h("td", {}, readOnly() ? "" : h("button.btn.ghost", { type: "button", onclick: async () => {
        const value = prompt(`Novo orçamento mensal (US$) para ${t.name}:`, t.monthly_budget_usd);
        if (value === null) return;
        try { await api.call("PATCH", `/v1/admin/teams/${t.id}`, { monthly_budget_usd: value }); renderApp(); } catch (err) { alert(err.message); }
      } }, "Alterar orçamento"))));
    mount(main,
      h("div.card", {}, h("h2", {}, "Equipes e orçamento do mês"), table(["Equipe", "Orçamento", "Gasto", "Situação", "Aviso em", "Pessoas", ""], rows)),
      writeForm("Criar equipe", [
        h("label", {}, "Nome", h("input", { name: "name", required: true })),
        h("label", {}, "Orçamento mensal (US$)", h("input", { name: "monthly_budget_usd", type: "number", step: "0.01", min: "0", required: true })),
        h("label", {}, "Aviso em (%)", h("input", { name: "warn_threshold_pct", type: "number", min: "1", max: "100", value: "80" })),
      ], async (data) => { await api.call("POST", "/v1/admin/teams", data); renderApp(); }));
  }

  function showSecret(box, label, token) {
    mount(box, h("div.msg.ok", {}, h("strong", {}, label), h("p", {}, "Copie agora: ele não aparece de novo."), h("div.secret", {}, token)));
  }

  async function usuarios(main) {
    await load();
    const secretBox = h("div");
    const rows = state.users.map((u) => h("tr", {},
      h("td", {}, u.name), h("td", {}, u.email), h("td", {}, u.role), h("td", {}, teamName(u.team_id)),
      h("td", {}, pill(u.disabled ? "blocked" : "active")),
      h("td", {}, readOnly() ? "" : [
        h("button.btn.ghost", { type: "button", onclick: async () => {
          try { await api.call("PATCH", `/v1/admin/users/${u.id}`, { disabled: !u.disabled }); renderApp(); } catch (err) { alert(err.message); }
        } }, u.disabled ? "Reativar" : "Desativar"), " ",
        h("button.btn.ghost", { type: "button", onclick: async () => {
          if (!confirm(`Gerar token novo para ${u.name}? O atual para de funcionar.`)) return;
          try { const r = await api.call("POST", `/v1/admin/users/${u.id}/rotate_token`); showSecret(secretBox, `Novo token de ${u.name}`, r.api_token); } catch (err) { alert(err.message); }
        } }, "Trocar token"),
      ])));
    mount(main, secretBox,
      h("div.card", {}, h("h2", {}, "Usuários"), table(["Nome", "E-mail", "Papel", "Equipe", "Situação", ""], rows)),
      writeForm("Criar usuário", [
        h("label", {}, "Nome", h("input", { name: "name", required: true })),
        h("label", {}, "E-mail", h("input", { name: "email", type: "email", required: true })),
        h("label", {}, "Equipe", h("select", { name: "team_id", required: true }, state.teams.map((t) => h("option", { value: t.id }, t.name)))),
        h("label", {}, "Papel", h("select", { name: "role" }, h("option", { value: "member" }, "membro"), h("option", { value: "admin" }, "admin"))),
      ], async (data) => {
        const r = await api.call("POST", "/v1/admin/users", data);
        await renderApp();
        showSecret(app.querySelector("main > div"), `Token de ${r.name}`, r.api_token);
      }));
  }

  async function modelos(main) {
    await load();
    const policyRows = state.models.flatMap((m) => m.policies.map((p) => h("tr", {},
      h("td", {}, m.display_name), h("td", {}, p.scope === "team" ? `Equipe: ${teamName(p.team_id)}` : `Pessoa: ${userName(p.user_id)}`),
      h("td", {}, pill(p.effect)),
      h("td", {}, readOnly() ? "" : h("button.btn.danger", { type: "button", onclick: async () => {
        try { await api.call("DELETE", `/v1/admin/model_policies/${p.id}`); renderApp(); } catch (err) { alert(err.message); }
      } }, "Remover")))));
    const scopeSelect = h("select", { name: "scope" }, h("option", { value: "team" }, "Equipe"), h("option", { value: "user" }, "Pessoa"));
    const targetSelect = h("select", { name: "target", required: true });
    const fillTargets = () => mount(targetSelect, (scopeSelect.value === "team" ? state.teams : state.users).map((x) => h("option", { value: x.id }, x.name)));
    scopeSelect.addEventListener("change", fillTargets);
    fillTargets();

    mount(main,
      h("div.card", {}, h("h2", {}, "Modelos do plano da empresa"),
        h("p.muted", {}, "Quem define o plano é a plataforma. Aqui você só restringe, por equipe ou pessoa; a regra da pessoa vale mais que a da equipe."),
        table(["Modelo", "Nível", "Situação", "Preço por 1 mil tokens (entrada / saída)", "Região"], state.models.map((m) => h("tr", {},
          h("td", {}, m.display_name), h("td", {}, m.tier), h("td", {}, pill(m.status)),
          h("td", {}, `US$ ${m.price_in_per_1k} / ${m.price_out_per_1k}`), h("td", {}, m.data_region))))),
      h("div.card", {}, h("h2", {}, "Restrições"), table(["Modelo", "Para quem", "Efeito", ""], policyRows)),
      writeForm("Adicionar restrição", [
        h("label", {}, "Modelo", h("select", { name: "llm_model_id", required: true }, state.models.map((m) => h("option", { value: m.id }, m.display_name)))),
        h("label", {}, "Para", scopeSelect), h("label", {}, "Quem", targetSelect),
        h("label", {}, "Efeito", h("select", { name: "effect" }, h("option", { value: "deny" }, "negar"), h("option", { value: "allow" }, "permitir"))),
      ], async (data) => {
        const body = { llm_model_id: data.llm_model_id, effect: data.effect };
        body[data.scope === "team" ? "team_id" : "user_id"] = data.target;
        await api.call("POST", "/v1/admin/model_policies", body);
        renderApp();
      }));
  }

  async function auditoria(main) {
    await load();
    const logs = await api.call("GET", "/v1/audit_logs?per_page=50");
    mount(main, h("div.card", {}, h("h2", {}, "Auditoria (últimos 50 eventos)"),
      h("p.muted", {}, "Metadados apenas: o conteúdo dos pedidos nunca é gravado aqui."),
      table(["Quando", "Ação", "Quem", "Modelo", "Custo", "Detalhes"], logs.data.map((l) => h("tr", {},
        h("td", {}, new Date(l.occurred_at).toLocaleString("pt-BR")), h("td", {}, l.action),
        h("td", {}, l.operator_id ? `Plataforma (${l.metadata.operator || l.operator_id})` : userName(l.actor_id)),
        h("td", {}, l.model || ""), h("td", {}, l.cost_usd === "0.000000" ? "" : `US$ ${l.cost_usd}`),
        h("td.muted", {}, l.metadata.reason || l.metadata.routing_reason || l.metadata.effect || ""))))));
  }

  api.token ? renderApp() : renderLogin();
})();
