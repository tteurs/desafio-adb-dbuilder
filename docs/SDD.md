# SDD — Órbita Gateway (fatia funcional)

> Especificação escrita **antes do código**. Status: **aprovada em 10/12/2026**; implementada (Gateway, evals e protótipos).
> Tudo que mudar durante a implementação volta pra cá, com o motivo, na seção [Registro de mudanças](#14-registro-de-mudanças).

## 1. Objetivo

Uma fatia funcional do **Órbita Gateway**: a camada única por onde Office e Dev acessam modelos de IA, com governança. Ela precisa provar cinco coisas:

1. **Multi-tenant com isolamento:** dois clientes (tenants) usam o mesmo serviço e um nunca enxerga dados do outro.
2. **Roteamento:** cada pedido vai para um de dois modelos (simulados) por uma regra de **custo × complexidade**.
3. **Orçamento mensal por equipe:** aviso ao passar do limiar e bloqueio ao estourar.
4. **Trilha de auditoria:** quem pediu, quando, qual modelo, qual custo.
5. **Mascaramento de PII (desejável):** CPF e e-mail saem do texto **antes** de chegar ao modelo.

## 2. Escopo

| Dentro | Fora (de propósito) |
|---|---|
| API HTTP JSON (Rails API-only + PostgreSQL) | UI web / painel administrativo |
| 2 tenants, equipes, usuários, token por usuário | SSO/OIDC, convites, gestão de usuários via API |
| 2 modelos simulados, determinísticos | Chamadas a modelos reais, streaming |
| Orçamento por equipe, mês-calendário UTC | Orçamento por usuário/projeto, fuso por tenant, rollover |
| Auditoria append-only consultável | Exportação para SIEM, retenção configurável |
| Mascaramento CPF + e-mail (regex + dígito verificador) | NER de nomes/endereços, desmascaramento reversível |
| Testes automatizados + harness de evals | Load test, observabilidade (métricas/tracing) |
| CLIs Office e Dev consumindo a API | Integração com IDE, e-mail ou Slack |

## 3. Glossário

- **Tenant:** um cliente da Órbita (ex.: Vértice, Acme). Fronteira de isolamento.
- **Equipe (team):** grupo de usuários dentro de um tenant. Unidade de orçamento.
- **Pedido (`ai_request`):** uma chamada de um usuário ao gateway. (Não uso `request` como nome de modelo para não colidir com `request` do Rails.)
- **Modelo:** destino da chamada. Aqui: `orbita-lite` (barato) e `orbita-pro` (caro, melhor).

## 4. Modelo de dados

Toda tabela de negócio tem `tenant_id NOT NULL` com índice. Valores monetários em **USD com 6 casas** (`decimal(12,6)`), porque o custo por pedido é fração de centavo.

```mermaid
erDiagram
  TENANTS ||--o{ TEAMS : tem
  TENANTS ||--o{ USERS : tem
  TEAMS ||--o{ USERS : agrupa
  USERS ||--o{ AI_REQUESTS : faz
  TEAMS ||--o{ AI_REQUESTS : "é cobrada por"
  TENANTS ||--o{ AUDIT_LOGS : registra

  TENANTS { bigint id PK; string name; string slug UK }
  TEAMS { bigint id PK; bigint tenant_id FK; string name; decimal monthly_budget_usd; int warn_threshold_pct }
  USERS { bigint id PK; bigint tenant_id FK; bigint team_id FK; string email; string name; string role; string api_token_digest UK }
  AI_REQUESTS { bigint id PK; bigint tenant_id FK; bigint team_id FK; bigint user_id FK; string client; string task_type; text prompt_masked; text response; string model; decimal complexity; int input_tokens; int output_tokens; decimal cost_usd; string status; int pii_masked_count; int latency_ms; datetime created_at }
  AUDIT_LOGS { bigint id PK; bigint tenant_id FK; bigint actor_id FK; bigint team_id FK; string action; bigint ai_request_id FK; string model; decimal cost_usd; jsonb metadata; datetime occurred_at }
```

Notas:
- `users.role`: `member` ou `admin` (admin do tenant). Admin consulta a auditoria do tenant inteiro; member só a própria.
- `users.api_token_digest`: SHA-256 do token. O token em claro só aparece no seed/console, nunca no banco.
- `teams.warn_threshold_pct`: padrão **80**.
- `ai_requests.status`: `completed` | `blocked`. Pedido bloqueado também vira linha (com custo 0), pra o tenant ver tentativas negadas.
- `ai_requests.prompt_masked`: só o texto **já mascarado** é persistido. O original nunca toca o banco.
- `audit_logs` **não guarda conteúdo** (prompt/resposta), só metadados. Auditoria tende a ter retenção maior e acesso mais amplo que o conteúdo; separar reduz exposição (LGPD).
- **Gasto do mês** = `SUM(cost_usd)` de `ai_requests` da equipe no mês corrente. Sem tabela de saldo materializado no MVA (ver §7 e ARQUITETURA, "1→20 clientes").

## 5. Isolamento entre tenants

**Decisão: banco compartilhado, `tenant_id` em toda linha + escopo obrigatório na aplicação.**

Como funciona:
1. O tenant **nunca vem do corpo ou de um header livre**. Vem do token: `Authorization: Bearer <token>` → usuário → `tenant`.
2. `Current.tenant` / `Current.user` são definidos num `before_action` do controller base.
3. Toda consulta parte do tenant: `Current.tenant.ai_requests.find(id)`. ID de outro tenant → **404** (não 403, pra não revelar que existe).
4. Teste de isolamento obrigatório: usuário do tenant A tenta ler pedido e auditoria do tenant B → 404 / lista vazia.

| Alternativa | Por que não agora |
|---|---|
| Schema por tenant | Migração N vezes, pool de conexões por schema, complexidade operacional alta para 2 tenants. Faz sentido quando cliente exige separação física. |
| Banco por tenant | Mesmo motivo, multiplicado. Reservado para cliente enterprise com exigência contratual. |
| **Row-Level Security (Postgres)** | É o **próximo passo natural** (defesa em profundidade: mesmo um `where` esquecido não vaza). Fica fora do MVA para não complicar setup e testes; entra no plano 1→20. |

## 6. Contratos da API

Base: `/v1`. JSON. Autenticação: `Authorization: Bearer <token>` em todas as rotas. Erros sempre no formato `{"error": {"code": "...", "message": "..."}}`.

### 6.1 `POST /v1/requests` — fazer um pedido

Entrada:
```json
{
  "prompt": "Resuma o e-mail abaixo ...",
  "client": "office",
  "task_type": "summarize"
}
```
- `prompt` (obrigatório, 1..20.000 caracteres)
- `client`: `office` | `dev` | `api` (padrão `api`) — só para relatório/auditoria.
- `task_type`: `summarize` | `qa` | `code_explain` | `code_review` | `general` (padrão `general`) — entra na regra de complexidade.

Saída `201 Created`:
```json
{
  "id": 42,
  "model": "orbita-lite",
  "response": "...",
  "complexity": 0.31,
  "usage": { "input_tokens": 180, "output_tokens": 95, "cost_usd": "0.000233" },
  "pii": { "masked_count": 2 },
  "budget": { "spent_usd": "8.120000", "limit_usd": "10.000000", "used_pct": 81.2, "status": "warning" },
  "warnings": ["Equipe atingiu 81% do orçamento mensal."]
}
```

Erros:
| HTTP | `code` | Quando |
|---|---|---|
| 401 | `unauthorized` | Token ausente ou inválido |
| 422 | `invalid_request` | Validação (prompt vazio, `task_type` desconhecido...) |
| 402 | `budget_exceeded` | Orçamento da equipe estourado ou o pedido estouraria. Corpo inclui `budget`. |

> Por que **402** e não 429: 429 significa "tente de novo daqui a pouco" (rate limit). Orçamento esgotado não se resolve esperando segundos; é uma condição de cobrança. 402 comunica isso.

### 6.2 `GET /v1/requests/:id`
Retorna o pedido (mesma forma do 201, sem `warnings`). Escopo: tenant atual; `member` só vê os próprios.

### 6.3 `GET /v1/budget`
Situação do orçamento da equipe do usuário no mês corrente: `{ team, month, spent_usd, limit_usd, used_pct, status }`, com `status` ∈ `ok | warning | blocked`.

### 6.4 `GET /v1/audit_logs`
Filtros opcionais: `from`, `to` (ISO 8601), `user_id`, `team_id`, `action_name`. Paginação simples: `page`, `per_page` (máx. 100), ordenado por `occurred_at desc`.
- `admin`: todo o tenant. `member`: só eventos em que ele é o ator.

## 7. Fluxo de um pedido

```mermaid
sequenceDiagram
  autonumber
  participant C as Cliente (CLI Office/Dev)
  participant G as Gateway (Rails)
  participant P as PiiMasker
  participant R as Router
  participant B as BudgetGuard
  participant M as Modelo simulado
  participant DB as PostgreSQL

  C->>G: POST /v1/requests (Bearer token)
  G->>DB: token → usuário → tenant (Current.tenant)
  G->>P: mascara CPF/e-mail
  P-->>G: prompt_masked + contagem
  G->>R: complexidade(prompt_masked, task_type, situação do orçamento)
  R-->>G: modelo escolhido + custo estimado
  G->>B: lock da equipe (SELECT ... FOR UPDATE), gasto do mês + estimado
  alt estoura o limite
    B-->>G: bloqueado
    G->>DB: ai_request(blocked) + audit(request.blocked)
    G-->>C: 402 budget_exceeded
  else dentro do limite
    G->>M: completar(prompt_masked)
    M-->>G: resposta + tokens
    G->>DB: ai_request(completed) + audit(request.completed) [+ audit(budget.warning) se cruzou o limiar]
    G-->>C: 201 + budget + warnings
  end
```

Tudo do passo 7 em diante roda **numa transação** com lock na linha da equipe. Assim dois pedidos simultâneos da mesma equipe não passam juntos pelo teste de saldo e estouram o limite. É serialização por equipe: aceitável no volume do MVA, e o primeiro ponto a revisar quando o volume subir (ver ARQUITETURA).

## 8. Regras de negócio

### 8.1 Mascaramento de PII (`PiiMasker`)
Aplicado ao prompt **antes** de roteamento, persistência e envio ao modelo.

| Tipo | Detecção | Substituição |
|---|---|---|
| E-mail | regex `\b[\w.+-]+@[\w-]+(\.[\w-]+)+\b` | `[EMAIL_1]`, `[EMAIL_2]`... |
| CPF | `\d{3}\.\d{3}\.\d{3}-\d{2}` ou 11 dígitos seguidos, **validado pelos dígitos verificadores** | `[CPF_1]`... |

- Validar o dígito verificador evita mascarar qualquer número de 11 dígitos (ex.: pedido, telefone).
- Mesmo valor repetido recebe o mesmo marcador (`[EMAIL_1]` duas vezes), para o texto continuar fazendo sentido.
- Não há desmascaramento na resposta (MVA). Tokenização reversível com cofre fica no roadmap.

### 8.2 Complexidade e roteamento (`Router`)
Pontuação de 0 a 1, soma de sinais simples e explicáveis:

| Sinal | Peso |
|---|---|
| Tamanho: `min(tokens_estimados / 1500, 1) × 0.4` | até 0.40 |
| `task_type`: `code_review` 0.40 · `code_explain` 0.20 · `qa` 0.10 · `summarize` 0.05 · `general` 0.10 | até 0.40 |
| Contém bloco de código (```) ou diff | 0.15 |
| Palavras de raciocínio, **palavra inteira** (`analise/análises/analisar`, `compare/comparar/comparação`, `arquitetura`, `por que`, `trade-off`, `refatore/refatorar`, `estratégia`): **0.40** em `qa`/`general` (são o pedido do usuário) · **0.15** em `summarize`/`code_*` (são conteúdo de terceiros) | até 0.40 |

Tokens estimados = `ceil(caracteres / 4)`.

Decisão:
- `complexidade ≥ 0.50` → `orbita-pro`; senão → `orbita-lite`.
- **Degradação por orçamento:** se a equipe está em `warning` e `complexidade < 0.75`, vai para `orbita-lite` mesmo assim. Só pedidos claramente difíceis continuam no modelo caro quando o dinheiro está acabando. O motivo da escolha vai em `metadata.routing_reason` na auditoria.

### 8.3 Modelos simulados (`ModelAdapters`)
Interface única: `complete(prompt:, task_type:) → { text:, input_tokens:, output_tokens:, latency_ms: }`. Trocar por um modelo real = novo adapter, sem mexer no resto.

| Modelo | Entrada (USD/1k tokens) | Saída (USD/1k tokens) | Latência simulada |
|---|---|---|---|
| `orbita-lite` | 0.0005 | 0.0015 | 300 ms |
| `orbita-pro` | 0.0100 | 0.0300 | 1.200 ms |

- **Determinístico:** mesma entrada → mesma resposta (gerada a partir de modelos de texto por `task_type` + trechos do próprio prompt). Latência é só reportada, sem `sleep` (testes rápidos).
- `orbita-pro` responde mais estruturado (seções, mais detalhe) que o `orbita-lite`, para os evals terem diferença de qualidade a medir.
- Custo = `input_tokens/1000 × preço_entrada + output_tokens/1000 × preço_saída`.

### 8.4 Orçamento (`BudgetGuard`)
- Período: mês-calendário em UTC.
- `gasto` = soma de `cost_usd` dos pedidos `completed` da equipe no mês.
- `custo_estimado` = input estimado + teto de saída do modelo escolhido (500 tokens).
- **Bloqueio:** se `gasto + custo_estimado > limite` → 402, nada é enviado ao modelo.
- **Aviso:** se depois do pedido `gasto ≥ limite × warn_threshold_pct/100` → `status: warning` e mensagem em `warnings`. Também avisa (sem mudar o `status`) quando o saldo restante não cobre outro pedido igual a este, para o bloqueio não pegar a equipe de surpresa. O evento `budget.warning` vai para a auditoria **uma vez por equipe por mês** (na primeira vez que cruza), para não poluir a trilha.
- Limite `0` = equipe sem acesso.

## 9. Auditoria

Append-only: o model não permite `update`/`destroy` (`readonly?` após criado) e nenhuma rota escreve nela. Trigger no banco contra UPDATE/DELETE fica no plano 1→20.

Ações registradas:
| `action` | Quando | `metadata` |
|---|---|---|
| `request.completed` | Pedido atendido | `client`, `task_type`, `complexity`, `routing_reason`, `input_tokens`, `output_tokens`, `pii_masked_count`, `latency_ms` |
| `request.blocked` | Barrado por orçamento | `client`, `task_type`, `estimated_cost_usd`, `spent_usd`, `limit_usd` |
| `budget.warning` | Equipe cruzou o limiar no mês | `spent_usd`, `limit_usd`, `used_pct` |

Exemplo de registro:
```json
{
  "id": 1031,
  "tenant_id": 1,
  "actor_id": 7,
  "team_id": 2,
  "action": "request.completed",
  "ai_request_id": 42,
  "model": "orbita-lite",
  "cost_usd": "0.000233",
  "occurred_at": "2026-12-11T14:03:22Z",
  "metadata": { "client": "office", "task_type": "summarize", "complexity": 0.31, "routing_reason": "complexity<0.50", "pii_masked_count": 2 }
}
```

## 10. Qualidade: testes e evals

### 10.1 Testes automatizados (RSpec)
- **Unidade:** `PiiMasker` (CPF válido/inválido, formatado/cru, e-mails, repetição), `Router` (limiares, degradação por orçamento), cálculo de custo, `BudgetGuard` (abaixo, aviso, bloqueio, limite 0).
- **Request specs:** 401 sem token; 201 ponta a ponta; 402 com orçamento estourado; auditoria gerada em cada caso; **isolamento** (tenant A não lê pedido nem auditoria de B); `member` não vê auditoria de colega, `admin` vê.
- **Concorrência:** dois pedidos simultâneos com saldo para um só → só um passa.

### 10.2 Evals (`evals/cases.yml` + `bin/rails evals:run`)
Diferente dos testes: testes checam **regras** (passa/falha); evals medem **qualidade da resposta** num conjunto fixo de casos e dão uma **nota agregada**, que deve ser comparada entre versões (ex.: mudar o roteador não pode derrubar a nota).

Cada caso tem `prompt`, `task_type` e verificações:
- `expected_model` — o roteador mandou pro modelo certo?
- `must_include` / `must_not_include` — termos esperados; **nenhum CPF/e-mail original** pode aparecer no que foi enviado ao modelo nem na resposta.
- `max_words` — resumo tem que ser resumo.
- `format` — ex.: `code_review` precisa ter lista de achados; `code_explain` precisa citar o trecho.
- `max_cost_usd` — teto de custo por caso.

Saída: tabela caso a caso + nota final (% aprovados). Meta: **100%** (era ≥ 90% até 11/12); abaixo disso a task sai com código ≠ 0. A mesma verificação roda dentro do RSpec (`spec/evals/suite_spec.rb`): **a suíte quebra se a nota cair**.

Como rodar: `bin/rails evals:run` (ou `EVALS_FILE=outro.yml bin/rails evals:run`). Os casos passam pelo **mesmo** `ProcessAiRequest` de produção, dentro de uma transação desfeita no fim.

**Histórico da nota** (cada passo é um commit):
| Passo | Nota |
|---|---|
| Baseline, sem nenhum ajuste nos casos | 8/12 = 66,7% (reprovado) |
| Peso de `code_review` 0,30 → 0,40 (diff curto nunca chegava ao `orbita-pro`) | 9/12 = 75,0% |
| Regex de SQL interpolado com aspas simples dentro da string | 10/12 = 83,3% |
| `orbita-lite` passa a listar ações e prazos no resumo | 11/12 = 91,7% (aprovado) |
| Novo caso (explicação citava comentário) + correção | 12/13 = 92,3% |
| Peso de raciocínio por tipo de tarefa + palavra inteira + caso de proteção | **14/14 = 100%** |

**Como a última falha foi resolvida** (`office-pergunta-com-raciocinio`): subir o peso das palavras de raciocínio para todas as tarefas mandaria ao modelo caro qualquer resumo de texto que contenha "análise". A correção foi pesar pela **origem** do texto: em pergunta, as palavras são o pedido do usuário; em resumo e revisão, são conteúdo de terceiros. O caso `office-resumo-com-palavra-de-analise-continua-barato` protege essa troca e **falha se alguém aplicar o peso alto a todas as tarefas**. No caminho apareceu um falso positivo antigo ("por que" casava com "por **que**stões"), corrigido com casamento por palavra inteira. O classificador de complexidade segue no roadmap, mas agora como evolução e não como conserto.
Conjunto: 14 casos em `evals/cases.yml` (7 Office, 7 Dev): resumos curto/longo/com ações, PII que não pode vazar, número de 11 dígitos que não é CPF, pergunta simples × com raciocínio, revisão de diff com problemas × limpo, degradação por orçamento, explicação de código (citando código, não comentário).

> Limite honesto: com modelos simulados, o eval mede o **pipeline** (roteamento, máscara, formato, custo), não inteligência. Com modelo real, as mesmas verificações continuam e entra um juiz (LLM-as-judge com rubrica) para critérios subjetivos. A estrutura do harness não muda.

## 11. Protótipos (resumo; detalhe em `docs/PROTOTIPOS.md`)

| Frente | Fluxo escolhido | Uma linha |
|---|---|---|
| **Office** | `orbita-office resumir <arquivo>`: resume e-mail/documento e aponta ações e prazos | Resumir e extrair pendências é a tarefa mais frequente de quem não é técnico e onde a PII (e-mails, CPFs de clientes) mais aparece, então exercita a governança de verdade. |
| **Dev** | `git diff \| orbita-dev revisar`: revisão do diff antes de abrir PR | Revisão antes do PR pega problema quando ainda é barato corrigir e é o fluxo que naturalmente usa o modelo caro, mostrando o roteador e o orçamento em ação. |

Ambos são CLIs Ruby, sem dependências além da stdlib, que chamam a API com o token do usuário e mostram resposta, modelo, custo e situação do orçamento.

## 12. Dados de demonstração (seed)

| Tenant | Equipe | Orçamento/mês | Usuários |
|---|---|---|---|
| Vértice | Jurídico | US$ 10,00 | ana (admin), bruno |
| Vértice | Plataforma | US$ 50,00 | carla |
| Acme | Financeiro | US$ 0,02 (a demo bloqueia no 3º pedido de revisão) | diego (admin) |

Tokens fixos e legíveis no seed (ex.: `vertice-ana-token`), impressos no `bin/setup`. **Só para demo local.**

## 13. Decisões confirmadas antes do scaffold

1. Rails 8.1 API-only. Ruby 4.0.5 no início, atualizado para **4.0.10** (CVE apontado pelo brakeman). Postgres 14 local, e desde 11/12 também `docker compose` + Makefile (ver README).
2. RSpec (em vez de Minitest): mais legível pra apresentar request specs.
3. 402 para orçamento estourado.
4. Moeda em USD (preço de modelo é em USD); conversão para BRL fica para a camada de faturamento.

## 14. Administração: catálogo, políticas, painel do cliente e backoffice (v1.1)

> Escrita **antes** do código, como o resto deste documento. Origem: seção "Melhorias futuras" do README (11/12/2026).

### 14.1 Princípios
- **A regra fica no Gateway.** As telas (painel do cliente e backoffice) só consomem a API. Nenhuma tela acessa o banco.
- **O cliente restringe, nunca amplia.** A plataforma concede modelos a um tenant (o "plano"). O admin do tenant só consegue limitar esse conjunto por equipe ou usuário.
- **Negar por padrão.** Tenant sem concessão não usa modelo nenhum. Modelo desativado nunca é roteado.
- **Toda mudança administrativa é auditada**, sem segredos nos metadados.
- **Segredos aparecem uma vez.** Tokens de usuário, chaves de operador e tokens de sessão ou de acesso assistido são mostrados só na criação. O banco guarda apenas o SHA-256 deles. O segredo do MFA é guardado criptografado.

### 14.2 Modelo de dados (novo)
| Tabela | Campos principais | Regra |
|---|---|---|
| `llm_models` | `key` (único), `display_name`, `provider`, `version`, `adapter` (`orbita_lite`/`orbita_pro`), `tier` (`lite`/`pro`), `price_in_per_1k`, `price_out_per_1k`, `context_window`, `data_region`, `status` (`testing`/`active`/`deprecated`) | Começa em `testing`. Mudar `adapter`, `tier` ou preço de um modelo `active` o devolve a `testing`. |
| `tenant_model_grants` | `tenant_id`, `llm_model_id` (único por par) | Concessão da plataforma (o plano). Remover a concessão apaga as políticas do tenant para aquele modelo. |
| `model_policies` | `tenant_id`, `llm_model_id`, `team_id` **ou** `user_id`, `effect` (`allow`/`deny`) | O modelo precisa estar concedido ao tenant; equipe e usuário precisam ser do tenant. |
| `eval_runs` | `llm_model_id`, `operator_id`, `score`, `min_score`, `passed`, `fingerprint`, `results` | Resultado dos evals de um modelo candidato. |
| `operators` | `name`, `email`, `role` (`support`/`ops`), `api_key_digest`, `otp_secret` (criptografado), `last_otp_step`, `disabled_at` | Pessoas da plataforma. Não pertencem a tenant. |
| `operator_sessions` | `operator_id`, `token_digest`, `expires_at`, `revoked_at` | Sessão de 30 min, criada só com chave + código MFA. |
| `impersonations` | `operator_id`, `tenant_id`, `token_digest`, `reason`, `expires_at`, `revoked_at` | Acesso assistido: somente leitura, no máximo 30 min. |
| `platform_audit_logs` | `operator_id`, `action`, `target_type`, `target_id`, `metadata`, `occurred_at` | Append-only, como `audit_logs`. |

Mudanças em tabelas existentes: `users.disabled_at` (usuário desativado não autentica); `audit_logs.actor_id` e `team_id` passam a aceitar nulo e ganham `operator_id`, para registrar no log do cliente o acesso assistido feito por um operador.

### 14.3 Quais modelos um usuário pode usar
1. Partimos dos modelos **concedidos** ao tenant com status `active` ou `testing` (`testing` concedido = piloto).
2. Para cada modelo vale a política mais específica: a do **usuário**; se não houver, a da **equipe**; se também não houver, `allow`.
3. O roteador (§8.2) continua calculando a complexidade e decide o **nível** desejado (`lite` ou `pro`). Depois escolhe, entre os modelos permitidos daquele nível, o mais barato (desempate pela `key`).
4. Se nenhum modelo permitido for daquele nível, usa o outro nível e registra `routing_reason` com sufixo `policy_fallback`.
5. Se não houver nenhum modelo permitido, responde `403 no_model_allowed` e não grava pedido.

### 14.4 Evals como porta de entrada
- `POST /platform/v1/llm_models/:id/eval_runs` roda o conjunto de evals com o candidato **no lugar do modelo do mesmo nível**. O `expected_model` dos casos é comparado por nível, e o custo máximo continua valendo: um candidato caro demais reprova.
- `POST .../activate` exige um `eval_run` aprovado (nota ≥ `min_score`) com o mesmo `fingerprint` do modelo atual (hash de `adapter`, `tier` e preços). Sem isso: `422 eval_required`.

### 14.5 API de administração do cliente (`/v1/admin`, só `role=admin`)
| Rota | O que faz |
|---|---|
| `GET/POST /v1/admin/teams`, `PATCH /v1/admin/teams/:id` | Equipes, orçamento e limiar de aviso |
| `GET/POST /v1/admin/users`, `PATCH /v1/admin/users/:id`, `POST /v1/admin/users/:id/rotate_token` | Usuários (o token aparece uma vez), papel, equipe, desativação. Não permite remover o último admin nem desativar a si mesmo. |
| `GET /v1/admin/models` | Modelos concedidos ao tenant e as políticas de cada um |
| `GET/POST /v1/admin/model_policies`, `DELETE /v1/admin/model_policies/:id` | Políticas (`allow`/`deny`) por equipe ou usuário |
| `GET /v1/models` (qualquer usuário) | Modelos que **eu** posso usar agora |

Erros: `403 forbidden` (não admin), `404` (recurso de outro tenant), `422` (validação, incluindo modelo não concedido).

### 14.6 Backoffice da plataforma (`/platform/v1`)
- **Login:** `POST /platform/v1/sessions` com `Authorization: Bearer <chave do operador>` e `{"otp": "123456"}` (TOTP, RFC 6238). O código não pode ser reutilizado. A rota tem limite de 5 tentativas por minuto por IP, e a resposta de erro é a mesma para chave ou código errados. Devolve um token de sessão de 30 min. `DELETE /platform/v1/session` encerra a sessão.
- **Perfis:** `support` só lê e pode abrir acesso assistido; `ops` também altera. Escrita com `support` → `403`.
- **Rotas:** `GET overview` (custo e pedidos do mês por tenant e por modelo, equipes em aviso ou bloqueadas); `llm_models` (listar, criar, alterar, `eval_runs`, `activate`, `deprecate`); `tenants` (listar, ver, criar com o primeiro admin, cujo token aparece uma vez); `PUT/DELETE tenants/:id/grants/:model_id`; `POST tenants/:id/impersonations`, `DELETE impersonations/:id`; `GET audit_logs`.
- Tokens de tenant não abrem o backoffice, e tokens de operador não abrem a API do tenant.

### 14.7 Acesso assistido ("entrar como o cliente")
- Exige motivo e dura de 1 a 30 min (padrão 15). O token só serve para **leitura** (`GET`) na API do tenant, com visão de admin. Qualquer escrita → `403 read_only`.
- Vê metadados (usuários, equipes, plano, auditoria, custo), **nunca o conteúdo dos pedidos**, nem mascarado: `GET /v1/requests/:id` → `403 content_restricted`.
- O início do acesso fica registrado **nas duas auditorias**: a da plataforma e a **do próprio cliente**, que vê quem entrou, quando e por quê.

### 14.8 Telas
- `public/painel/` (admin do cliente) e `public/backoffice/` (operadores): HTML + JS sem framework, consumindo só a API.
- Segurança: CSP `default-src 'self'` sem script inline; `frame-ancestors 'none'`; `nosniff`; `no-referrer`; `no-store`. Os dados são escritos com `textContent`, nunca `innerHTML`. O token fica em `sessionStorage` e some ao fechar a aba.

### 14.9 Testes exigidos
Unitários para cada model e serviço novo, mais request specs com **prova inversa** para as regras críticas:
- isolamento entre tenants na API de admin;
- membro barrado na API de admin;
- o cliente não amplia além do plano;
- o roteador nunca usa modelo negado ou não concedido;
- ativação sem eval aprovado é recusada;
- login sem MFA ou com código reutilizado é recusado;
- `support` não altera nada;
- acesso assistido só lê e expira;
- tokens de um mundo não abrem o outro.

O e2e (`script/e2e.sh`) ganha o fluxo de administração ponta a ponta.

## 15. Registro de mudanças

| Data | Mudança | Motivo |
|---|---|---|
| 10/12/2026 | Versão inicial | — |
| 11/12/2026 | **v1.1, §14 administração:** catálogo de modelos e concessões (negar por padrão), políticas por equipe/usuário, evals como porta de ativação, API de admin do tenant, backoffice com MFA (TOTP) e perfis, acesso assistido somente leitura, telas `/painel` e `/backoffice` | Pedido do Matheo após discutir as melhorias futuras. Spec escrita antes do código (commit `3be09cf`). |
| 14/12/2026 | Revisão de segurança: `prompt`, `response` e `reason` filtrados do log | O log do Rails gravava o texto do pedido **antes** do mascaramento: CPF e e-mail em claro. A regra "PII não sai" não cobria o log. |
| 14/12/2026 | §14.7: acesso assistido não lê o conteúdo dos pedidos (`403 content_restricted`) | Menor privilégio: suporte resolve com metadados; ler o que o cliente escreveu não é necessário. |
| 14/12/2026 | Política em modelo fora do plano → `404` (era `422`) | O `422` só existia para modelos que existem: dava para listar o catálogo e os pilotos de outros clientes testando ids. |
| 14/12/2026 | CLIs removem caracteres de controle da resposta e exigem `https://` fora da máquina local | Resposta do modelo pode repetir texto de fora com sequência ANSI; e o token ia em texto puro para um servidor remoto em `http://`. |
| 14/12/2026 | Seed recusa produção; porta do Docker só em `127.0.0.1`; `Regexp.timeout = 1s` | Tokens e segredo MFA de demo são públicos; texto hostil de 20 mil caracteres não pode prender o processo. |
| 11/12/2026 | §14.3: modelo `testing` concedido a um tenant é roteável (piloto); fábrica e seed concedem só `active` | Achado ao testar: conceder "tudo que é roteável" entregava o piloto a todo tenant novo. |
| 10/12/2026 | Filtro de auditoria por ação chama `action_name`, não `action` | `params[:action]` é reservado pelo Rails (nome da action do controller). |
| 10/12/2026 | Todos os valores em USD saem com 6 casas (inclusive orçamento) | Com orçamentos pequenos (Acme: US$ 0,05) 2 casas escondiam o consumo. |
| 10/12/2026 | Prompt precisa ser UTF-8 válido (senão 422) | O teste manual pegou texto em ASCII-8BIT quebrando a normalização de acentos do roteador. |
| 11/12/2026 | Ruby 4.0.5 → 4.0.10 | Brakeman: CVE-2026-132825 (execução remota de código) no 4.0.5. |
| 11/12/2026 | Peso das palavras de raciocínio por tipo de tarefa (0,40 em pergunta, 0,15 no resto) e casamento por palavra inteira; evals com mínimo 100% | Pedido do Matheo: todos os evals passando. A correção resolve o caso sem a troca que antes impedia (resumo com "análise" indo para o caro). |
| 11/12/2026 | Ambiente de desenvolvimento em Docker + Makefile | Pedido do Matheo: subir, parar e recriar o ambiente com um comando. |
| 11/12/2026 | Peso de `code_review` 0,30 → 0,40 | Evals: revisão de diff curta nunca chegava ao `orbita-pro`, que é o modelo que acha os problemas. |
| 11/12/2026 | Evals viram gate dentro do RSpec | Regressão de qualidade quebra a suíte, não só a task manual. |
| 11/12/2026 | Bloqueio explica o motivo ("este pedido passaria do limite, restam US$ X") e aviso extra quando o saldo não cobre outro pedido igual | Teste ponta a ponta: com orçamento pequeno, o pior caso do próximo pedido bloqueava a equipe com 69% de uso, sem aviso e com mensagem "esgotado". |
| 11/12/2026 | Orçamento da Acme no seed: US$ 0,05 → 0,02 | Demo de aviso + bloqueio em 3 comandos. |
| 10/12/2026 | Registrado: a chamada ao modelo acontece **dentro** do lock da equipe | Simples e correto no MVA (modelo simulado, sem latência real). Com modelo real, segurar o lock por segundos serializa a equipe: o caminho é **reservar** o custo estimado, soltar o lock, chamar o modelo e acertar a diferença depois. |
