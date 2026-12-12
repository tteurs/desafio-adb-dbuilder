# Órbita: Gateway, Office e Dev

**Versão 1.0** (tag `v1.0`) · Rails 8.1 API-only · Ruby 4.0.10 · PostgreSQL 16 · 99 specs · e2e com 17 checagens · evals 14/14 = 100%

Desafio técnico de Tech Lead (ADB Builder). Uma fatia funcional do **Órbita Gateway**, a camada única de acesso a modelos de IA com governança, e dois protótipos sobre ela: **Office** (resumir com ações e prazos) e **Dev** (revisar o diff antes do PR).

O Gateway:
- atende **dois tenants com dados isolados** (o tenant vem do token, nunca do pedido);
- **roteia** cada pedido entre dois modelos simulados por **custo × complexidade**;
- aplica **orçamento mensal por equipe** com **aviso e bloqueio**;
- grava **trilha de auditoria** (quem, quando, modelo, custo), sem conteúdo;
- **mascara CPF e e-mail** antes de o texto chegar ao modelo ou ao banco.

## Sumário

- [Documentos](#documentos)
- [Início rápido com Docker + Makefile](#jeito-mais-rápido-docker--makefile)
- [Sem Docker](#sem-docker)
- [Testes e evals](#testes-e-evals)
- [Rodar o Gateway e as CLIs](#rodar-o-gateway-e-as-clis)
- [API](#api)
- [Como o Gateway decide](#como-o-gateway-decide)
- [Configuração](#configuração)
- [Estrutura](#estrutura)
- [Solução de problemas](#solução-de-problemas)
- [O que ficou de fora](#o-que-ficou-de-fora-e-por-quê)
- [Melhorias futuras](#melhorias-futuras)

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

## Como o Gateway decide

Cada `POST /v1/requests` passa, nesta ordem, por:

1. **Autenticação:** o token Bearer vira `Current.user` e `Current.tenant`. No banco fica só o SHA-256 do token.
2. **Máscara de PII:** CPF (só se os dígitos verificadores forem válidos) e e-mail são trocados por marcadores numerados (`[CPF_1]`, `[EMAIL_1]`; o mesmo valor recebe sempre o mesmo marcador) antes de ir ao modelo ou ao banco.
3. **Roteamento:** a nota de complexidade vai de 0 a 1 e soma:
   - tamanho do texto (até 0,40);
   - tipo de tarefa: `code_review` 0,40; `code_explain` 0,20; `qa` e `general` 0,10; `summarize` 0,05;
   - presença de código (0,15);
   - palavras de raciocínio, como "compare" e "por que", casadas por palavra inteira: 0,40 em pergunta e 0,15 no resto.

   Com nota **< 0,50**, o pedido vai para o `orbita-lite`; com nota ≥ 0,50, para o `orbita-pro`. Quando a equipe já está em aviso, só pedidos com nota ≥ 0,75 continuam no `orbita-pro`.
4. **Orçamento da equipe:** o mês vai do 1º dia ao fim do mês, em UTC. Antes de chamar o modelo, o Gateway estima o pior caso do pedido (500 tokens de saída) e faz duas checagens:
   - se esse pior caso passar do limite, o pedido é **bloqueado** com `402`, uma mensagem explicativa e um registro na auditoria;
   - se o gasto chegar a **80%** (`warn_threshold_pct`) ou o saldo não cobrir outro pedido igual, a resposta sai com **aviso**.

   A checagem trava a linha da equipe, então pedidos simultâneos não estouram o limite.
5. **Auditoria:** grava quem, quando, tenant, equipe, modelo, tokens, custo e motivo do roteamento, **sem o conteúdo** do pedido. Os registros não podem ser alterados nem apagados.

Modelos simulados (determinísticos, preço por 1 mil tokens):

| Modelo | Entrada | Saída | Uso |
|---|---|---|---|
| `orbita-lite` | US$ 0,0005 | US$ 0,0015 | Resumos, perguntas simples |
| `orbita-pro` | US$ 0,0100 | US$ 0,0300 | Revisão de código, raciocínio |

## Configuração

| Variável | Onde | Padrão | Para quê |
|---|---|---|---|
| `ORBITA_TOKEN` | CLIs | (obrigatório) | Token do usuário |
| `ORBITA_URL` | CLIs, `script/demo.sh`, `script/e2e.sh` | `http://localhost:3000` nas CLIs e `http://localhost:3100` nos scripts | Endereço do Gateway |
| `PORT` | Makefile | `3100` | Porta exposta no host (`make start PORT=3200`) |
| `DEMO_FAST` | `make demo` | vazio | `1` roda a demo sem pausas |
| `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD` | `config/database.yml` | socket local, 5432 | Banco fora do padrão (o Docker usa `db`/`orbita`) |
| `DATABASE_URL` | Rails | — | Alternativa às variáveis acima |
| `EVALS_FILE` | `evals:run` | `evals/cases.yml` | Outro conjunto de casos |

Nenhum segredo real é necessário para rodar localmente. O `config/master.key` não está no repositório e não faz falta no ambiente de desenvolvimento.

## Estrutura

```
app/models/        Tenant, Team, User, AiRequest, AuditLog (append-only), Current
app/services/      PiiMasker, Router, BudgetStatus, ProcessAiRequest, LlmAdapters (modelos simulados)
app/controllers/v1 requests, budget, audit_logs
app/services/llm_adapters/ orbita_lite, orbita_pro (preço e resposta simulada)
lib/evals/         runner, verificações e relatório dos evals
evals/cases.yml    casos de eval
clients/orbita/    cliente HTTP e CLIs (só stdlib, sem Rails)
bin/orbita-*       executáveis das CLIs
exemplos/          e-mail e diff usados na demo
spec/              testes (RSpec): models, services, requests, evals, clients, fluxo
script/demo.sh     demo da apresentação (6 passos)
script/e2e.sh      e2e contra o servidor rodando
docs/              SDD, arquitetura, protótipos, roadmap, uso de IA, roteiro da apresentação
Dockerfile, docker-compose.yml, Makefile   ambiente de desenvolvimento
```

## Solução de problemas

| Sintoma | Causa provável e solução |
|---|---|
| Comandos `docker` travam sem erro | O daemon do Docker (Docker Desktop/OrbStack) está fechado ou ainda subindo. Abra o app e aguarde até `docker version` mostrar a linha `Server`. |
| `port is already allocated` no `make start` | A porta 3100 está em uso. Use `make start PORT=3200`. |
| CLI responde `bloqueado` na equipe Acme | É esperado: o limite é US$ 0,02. Use `make seed` (ou `bin/rails db:seed:replant`) para zerar. |
| CLI no host não conecta | Confira `ORBITA_URL=http://localhost:3100` e se `curl localhost:3100/up` responde 200. |
| Caracteres estranhos na saída da CLI | Terminal sem UTF-8: `export LANG=en_US.UTF-8`. |
| Versão errada do Ruby fora do Docker | Use `mise install` (lê o `mise.toml`) e rode os comandos com `mise exec --`. |
| Estado estranho no ambiente | `make recreate` apaga tudo e sobe do zero. |

## O que ficou de fora (e por quê)

Entrega parcial aceita pelo enunciado; tudo abaixo é escolha de escopo, registrada no SDD e na arquitetura:

- **Modelos reais:** os modelos são simulados e determinísticos, para testes e evals reprodutíveis e sem custo. Trocar é escrever um adapter (`LlmAdapters`).
- **SSO, painel admin, faturamento, API de gestão de tenants:** fora do núcleo pedido; estão no roadmap (Fase 1 e 3).
- **Row-Level Security, trigger de imutabilidade da auditoria, reserva de custo:** reforços do plano 1→20 clientes (ARQUITETURA §6).
- **Interface gráfica:** os protótipos são CLIs, como o enunciado permite; o fluxo está nos diagramas.

## Melhorias futuras

> Seção em aberto: os itens entram aqui à medida que forem discutidos e decididos.
>
> Princípio dos itens de administração: a **regra fica no Gateway** (API de administração) e as telas apenas a consomem. Nenhuma tela acessa o banco direto, para não contornar isolamento e auditoria. Ordem sugerida: catálogo + políticas → API de administração → painel do cliente → backoffice da plataforma. Tecnologia sugerida para as telas: app Rails separado com Hotwire (ou React, conforme a equipe).

| Melhoria | Motivo | Prioridade | Status |
|---|---|---|---|
| **Catálogo de modelos e variantes** no banco: fornecedor, versão, preço, contexto, região dos dados, situação (ativo / em teste / desativado). Adapters leem o preço do catálogo. | Modelos e preços estão fixos no código; trocar ou desativar versão exige deploy. | Alta (com o 1º modelo real) | Proposta |
| **Políticas de acesso a modelos** por tenant, com ajuste por equipe e usuário (o mais específico vale), modelo padrão por tarefa. O roteador escolhe só entre os permitidos; sem modelo permitido → erro claro. Mudanças auditadas. | Contrato e LGPD (fornecedor/região por cliente), custo por plano, lançamento gradual de versões. | Alta (com o 1º modelo real) | Proposta |
| **Evals como porta de entrada:** modelo novo só fica ativo no catálogo se passar nos evals. | Reaproveita o harness atual; impede ativar modelo que piora a qualidade. | Média | Proposta |
| **API de administração** no Gateway (`/admin/v1`) com a regra "o cliente restringe, nunca amplia além do plano". | A regra fica num lugar só, valendo para tela, CLI e automação; testável com os request specs de isolamento. | Alta (pré-requisito do backoffice) | Proposta |
| **Painel do cliente** (admin do tenant): equipes, usuários, orçamentos, modelos liberados dentro do plano, auditoria e consumo. Só os dados do próprio tenant. | É o que o cliente usa no dia a dia e o que vende; hoje a administração é por seed e console. | Média | Proposta |
| **Backoffice da plataforma** (equipe da ADB): catálogo, tenants e planos, custo e uso de todos os clientes, alertas. Login separado com SSO e MFA, perfis de acesso (suporte só lê, operação altera), auditoria de toda ação, "entrar como o cliente" só explícito, com prazo e registrado. | Visão de todos os clientes num lugar só; é o ponto mais sensível, por isso o desenho de segurança vem junto. | Média (começa como console Rails auditado) | Proposta |
| _(próximos itens a definir)_ | | | |
