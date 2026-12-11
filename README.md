# Órbita: Gateway, Office e Dev

Desafio técnico de Tech Lead (ADB Builder). Uma fatia funcional do **Órbita Gateway**, a camada única de acesso a modelos de IA com governança, e dois protótipos sobre ela: **Office** (resumir com ações e prazos) e **Dev** (revisar o diff antes do PR).

O Gateway:
- atende **dois tenants com dados isolados** (o tenant vem do token, nunca do pedido);
- **roteia** cada pedido entre dois modelos simulados por **custo × complexidade**;
- aplica **orçamento mensal por equipe** com **aviso e bloqueio**;
- grava **trilha de auditoria** (quem, quando, modelo, custo), sem conteúdo;
- **mascara CPF e e-mail** antes de o texto chegar ao modelo ou ao banco.

## Documentos

| Documento | Conteúdo |
|---|---|
| [docs/SDD.md](docs/SDD.md) | Especificação escrita **antes** do código, com registro de mudanças |
| [docs/ARQUITETURA.md](docs/ARQUITETURA.md) | Desenho da Órbita completa, decisões e trade-offs, MVA, 1→20 clientes |
| [docs/PROTOTIPOS.md](docs/PROTOTIPOS.md) | Fluxos do Office e do Dev (Mermaid), motivo de cada escolha, saídas reais |
| [docs/ROADMAP.md](docs/ROADMAP.md) | 12 meses em 4 fases, o que fica de fora, o que mudaria a ordem |
| [docs/USO-DE-IA.md](docs/USO-DE-IA.md) | Como usei IA, incluindo o que precisou ser corrigido |

## Jeito mais rápido: Docker + Makefile

Só precisa de Docker (Docker Desktop, OrbStack ou similar) e `make`.

```bash
make start
```

Constrói a imagem, sobe Postgres + Gateway em `http://localhost:3100`, prepara o banco e roda o seed. Na primeira vez leva alguns minutos.

| Comando | O que faz |
|---|---|
| `make start` | Sobe o ambiente (build se preciso) e espera ficar saudável |
| `make stop` | Para os containers, **mantendo** banco e gems |
| `make restart` | `stop` + `start` |
| `make recreate` | Apaga **tudo** (containers, banco, gems), reconstrói e sobe do zero com o seed |
| `make test` | **Suíte completa** RSpec (unitários, regras de negócio, fluxo do desafio, gate de evals) no banco de teste |
| `make e2e` | **End-to-end**: fluxo do desafio (`spec/fluxo`) + `script/e2e.sh`, que roda as CLIs e a API **contra o servidor de pé**, por HTTP de verdade (17 checagens; refaz o seed) |
| `make test-all` | Tudo: `test` + `e2e` + `evals` + `lint`. Sai com erro se qualquer parte falhar |
| `make evals` | Evals com a nota (mínimo 100%) |
| `make demo` | Demo da apresentação (`DEMO_FAST=1` sem pausas) |
| `make lint` | Rubocop + Brakeman |
| `make seed` / `make logs` / `make shell` / `make console` | Utilitários |
| `make help` | Lista todos os alvos |

As CLIs rodam no container (`make cli-office ARGS="resumir exemplos/email-cliente.txt"`) ou no host contra a porta 3100 (`ORBITA_URL=http://localhost:3100`). Outra porta: `make start PORT=3200`.

## Sem Docker

### Pré-requisitos

- Ruby 4.0.10 (`.ruby-version` e `mise.toml`; o 4.0.5 tem CVE de execução remota de código)
- PostgreSQL 14+ rodando localmente (usuário do sistema com permissão de criar banco), ou `DATABASE_URL` apontando para outro

### Instalar

```bash
bin/setup --skip-server
```

Instala as gems, cria o banco, roda as migrations e o seed, que imprime os tokens de demonstração:

| Tenant | Equipe | Orçamento/mês | Usuário | Token |
|---|---|---|---|---|
| Vértice | Jurídico | US$ 10,00 | ana (admin) | `vertice-ana-token` |
| Vértice | Jurídico | US$ 10,00 | bruno | `vertice-bruno-token` |
| Vértice | Plataforma | US$ 50,00 | carla | `vertice-carla-token` |
| Acme | Financeiro | US$ 0,02 | diego (admin) | `acme-diego-token` |

Tokens legíveis **só para demo local**: no banco fica apenas o SHA-256 deles. Para voltar ao estado inicial: `bin/rails db:seed:replant`.

## Testes e evals

```bash
bundle exec rspec
```

99 specs: unitários (models, serviços, evals, clientes), de regra de negócio (isolamento entre tenants, roteamento, orçamento com aviso/bloqueio, concorrência, auditoria, PII, CLIs ponta a ponta) e, em `spec/fluxo/`, o **teste de fluxo do desafio**. Ele percorre a Parte 1 e a Parte 2 do enunciado num cenário único com dois clientes e confere a lista de entregáveis, incluindo que a spec foi escrita antes do código. A suíte também roda os evals como gate: se **um único** caso de eval falhar, ela quebra (mínimo 100%).

```bash
bin/rails evals:run
```

Roda os 14 casos de [evals/cases.yml](evals/cases.yml) pelo mesmo caminho de produção e imprime a nota: hoje 14/14 = 100%. A evolução, de 66,7% até 100%, está no SDD §10.2.

## Rodar o Gateway e as CLIs

```bash
bin/rails server -p 3100
```

Em outro terminal:

```bash
export ORBITA_URL=http://localhost:3100
```

```bash
ORBITA_TOKEN=vertice-bruno-token bin/orbita-office resumir exemplos/email-cliente.txt
```

```bash
ORBITA_TOKEN=vertice-carla-token bin/orbita-dev revisar < exemplos/pr-busca.diff
```

Demo de aviso e bloqueio (a equipe da Acme bloqueia no 3º pedido):

```bash
for i in 1 2 3; do ORBITA_TOKEN=acme-diego-token bin/orbita-dev revisar < exemplos/pr-busca.diff; done
```

Outros comandos: `orbita-dev explicar <arquivo>`, `orbita-office orcamento`, `--help` em ambas.

## API

Todas as rotas exigem `Authorization: Bearer <token>`. Erros: `{"error": {"code", "message"}}`.

| Método e rota | O que faz |
|---|---|
| `POST /v1/requests` | Pedido ao modelo. Corpo: `prompt`, `task_type` (`summarize`, `qa`, `code_explain`, `code_review`, `general`), `client` (`office`, `dev`, `api`). `201` com resposta, modelo, custo, PII mascarada e orçamento; `402 budget_exceeded`; `422 invalid_request`. |
| `GET /v1/requests/:id` | Um pedido do tenant (member só os próprios). Outro tenant → `404`. |
| `GET /v1/budget` | Orçamento da equipe no mês: gasto, limite, %, `ok`/`warning`/`blocked`. |
| `GET /v1/audit_logs` | Trilha de auditoria. Filtros: `from`, `to` (ISO 8601), `user_id`, `team_id`, `action_name`, `page`, `per_page`. Admin vê o tenant; member, só os próprios eventos. |

```bash
curl -s -X POST http://localhost:3100/v1/requests \
  -H "Authorization: Bearer vertice-ana-token" -H "Content-Type: application/json" \
  -d '{"prompt":"Qual o prazo do contrato?","task_type":"qa","client":"api"}'
```

```bash
curl -s "http://localhost:3100/v1/audit_logs?per_page=5" -H "Authorization: Bearer vertice-ana-token"
```

## Estrutura

```
app/models/        Tenant, Team, User, AiRequest, AuditLog (append-only), Current
app/services/      PiiMasker, Router, BudgetStatus, ProcessAiRequest, LlmAdapters (modelos simulados)
app/controllers/v1 requests, budget, audit_logs
lib/evals/         runner, verificações e relatório dos evals
evals/cases.yml    casos de eval
clients/orbita/    cliente HTTP e CLIs (só stdlib, sem Rails)
bin/orbita-*       executáveis das CLIs
exemplos/          e-mail e diff usados na demo
spec/              testes (RSpec)
```

## O que ficou de fora (e por quê)

Entrega parcial aceita pelo enunciado; tudo abaixo é escolha de escopo, registrada no SDD e na arquitetura:

- **Modelos reais:** os modelos são simulados e determinísticos, para testes e evals reprodutíveis e sem custo. Trocar é escrever um adapter (`LlmAdapters`).
- **SSO, painel admin, faturamento, API de gestão de tenants:** fora do núcleo pedido; estão no roadmap (Fase 1 e 3).
- **Row-Level Security, trigger de imutabilidade da auditoria, reserva de custo:** reforços do plano 1→20 clientes (ARQUITETURA §6).
- **Interface gráfica:** os protótipos são CLIs, como o enunciado permite; o fluxo está nos diagramas.
