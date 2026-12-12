# Roadmap de 12 meses: Órbita, de uso interno a produto

**Meta:** em 12 meses a Órbita sai de ferramenta interna da Vértice (1.200 pessoas) para produto vendido a outras empresas.
**Premissa:** time técnico pequeno. Por isso cada fase tem **um objetivo só**, e a ordem segue o risco: primeiro provar valor com segurança dentro de casa, depois tornar vendável, depois escalar.

```mermaid
gantt
  dateFormat YYYY-MM
  axisFormat %b/%y
  section Fase 1 · Valor interno
  Gateway com modelo real + Office (resumir)     :f1, 2027-01, 3M
  section Fase 2 · Dev e qualidade
  Dev (revisão de PR) + evals online             :f2, after f1, 3M
  section Fase 3 · Pronto para vender
  SSO, RLS, faturamento, painel admin             :f3, after f2, 3M
  section Fase 4 · Primeiros clientes
  2-3 pilotos externos + agentes do Dev           :f4, after f3, 3M
```

## Fase 1 (meses 1–3): valor interno com segurança

**Objetivo:** Office usado de verdade por 2–3 áreas da Vértice, com governança que o jurídico aprova.

Entra:
- Gateway da fatia atual em produção, com **1 modelo real barato + 1 caro** atrás dos adapters (reserva de custo no lugar do lock longo).
- Office: resumir com ações e prazos em **add-in de e-mail** (onde o fluxo acontece), além da CLI.
- SSO com o IdP da Vértice (era token estático).
- Observabilidade mínima: custo e latência por equipe, alerta de orçamento para o gestor.
- Evals rodando no CI com modelo real; LLM-as-judge para critérios subjetivos (resumo fiel, ações corretas).

Fica de fora: Dev, painel admin, faturamento, multi-tenant externo (só a Vértice).

**Pronto quando:** ≥ 30% das pessoas das áreas piloto usam toda semana, nota dos evals ≥ 90% com modelo real, zero incidente de PII.

## Fase 2 (meses 4–6): Dev e qualidade contínua

**Objetivo:** Dev revisando PRs no fluxo real dos times da Vértice, e qualidade medida em produção, não só no CI.

Entra:
- Dev: **bot de PR** (comenta no PR) + CLI; veredito estruturado na API (vira gate opcional de CI).
- Classificador de complexidade no roteador. A heurística acerta os 14 evals, mas só depois de ajustes manuais (peso por tipo de tarefa, palavra inteira). Com tráfego real, ela não escala.
- **Evals online**: amostragem de respostas reais avaliadas por juiz + feedback 👍/👎 do usuário.
- PII com NER (nomes, endereços, telefones) e tokenização reversível.

Fica de fora: agentes autônomos (só revisão e explicação), clientes externos.

**Pronto quando:** % de PRs com achado aceito pelo dev > 30%, custo por revisão estável, taxa de 👎 < 15%.

## Fase 3 (meses 7–9): pronto para vender

**Objetivo:** um cliente externo consegue entrar sem ninguém do time mexer no banco.

Entra:
- **Isolamento reforçado**: Row-Level Security no Postgres; teste de isolamento como gate de deploy.
- Onboarding self-service: tenant, equipes, orçamentos, convites (SCIM para clientes com IdP).
- **Painel do admin do cliente**: uso, custo, auditoria, ajuste de orçamento. *Adiantado: a primeira versão (painel, backoffice, catálogo e plano por cliente) já está na v1.1.*
- Faturamento por tenant (repasse de custo de modelo + margem), fuso e ciclo por tenant.
- Auditoria com trigger de imutabilidade + exportação para SIEM.
- Documentação de segurança e LGPD para o comercial (DPA, retenção, sub-processadores).

Fica de fora: modelo on-prem, schema dedicado por cliente, marketplace de conectores.

**Pronto quando:** um tenant de teste é criado e usado ponta a ponta sem intervenção manual, e o checklist de segurança passa numa revisão externa.

## Fase 4 (meses 10–12): primeiros clientes e agentes

**Objetivo:** 2–3 clientes externos pagando, e o Dev dando o primeiro passo para agentes.

Entra:
- Pilotos com 2–3 clientes, com sucesso definido no contrato (uso semanal, economia de tempo).
- Fallback entre provedores e SLA (fila, retry, streaming).
- Dev: **agentes com ferramentas em sandbox** (ex.: abrir PR de correção para achados simples), com limite de passos e de custo por tarefa no Gateway.
- Opção de "traga seu modelo" (endpoint do cliente atrás do adapter) para quem não pode enviar dado para fora.

Fica de fora: banco dedicado por cliente (só sob contrato enterprise), novas frentes além de Office/Dev.

**Pronto quando:** 2 clientes renovam depois do piloto, e o custo de servir um cliente novo é previsível.

## O que fica de fora do ano inteiro (de propósito)

- Treinar ou ajustar modelos próprios (fine-tuning): adapter + bons prompts + evals resolvem o ano 1.
- Terceira frente além de Office e Dev.
- Banco/schema por tenant como padrão (só exceção contratual).
- App mobile.

## O que faria mudar a ordem

| Se acontecer... | Muda assim |
|---|---|
| Um cliente externo grande quer assinar **antes** do mês 7 | Puxar a Fase 3 (RLS, SSO, painel admin) para antes da Fase 2; o Dev espera. Venda paga o time. |
| Adoção do Office na Fase 1 fica **abaixo de 15%** | Não avança para o Dev: entrevistar usuários e trocar o fluxo do Office (ex.: redigir em vez de resumir). Plataforma sem uso não vende. |
| Incidente de PII ou exigência regulatória (cliente financeiro/saúde) | NER + tokenização reversível + auditoria imutável sobem para o topo, antes de qualquer funcionalidade. |
| Custo de modelo passa de ~40% da receita/orçamento | Classificador de complexidade e cache sobem de prioridade; avaliar modelo próprio/on-prem para tarefas baratas. |
| Desenvolvedores pedem agentes mais do que revisão | Agentes do Dev antecipados para a Fase 2, com limites de custo por tarefa no Gateway desde o início. |
| Time não cresce (continua pequeno) | Cortar a Fase 4 para 1 piloto e adiar agentes; priorizar o que torna a operação barata (self-service, observabilidade). |
