# Órbita: Gateway, Office e Dev

**Versão 1.1** (administração: catálogo, políticas, painel e backoffice; a 1.0 é a tag `v1.0`) · Rails 8.1 API-only · Ruby 4.0.10 · PostgreSQL 16 · 212 specs · e2e com 37 checagens · evals 14/14 = 100%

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
- [Administração: painel do cliente e backoffice](#administração-painel-do-cliente-e-backoffice)
- [Telas e demonstração](#telas-e-demonstração)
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
| `make e2e` | **End-to-end**: fluxo do desafio (`spec/fluxo`) + `script/e2e.sh`, que roda as CLIs e a API **contra o servidor de pé**, por HTTP de verdade (37 checagens, incluindo administração e backoffice; refaz o seed) |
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

212 specs: unitários (models, serviços, TOTP com os vetores da RFC 6238, evals, clientes), de regra de negócio (isolamento entre tenants, roteamento, orçamento com aviso/bloqueio, concorrência, auditoria, PII, CLIs ponta a ponta, catálogo e plano, políticas, evals como porta, API de admin, login MFA, perfis do backoffice, acesso assistido), de segurança (telas, log sem PII, seed bloqueado em produção, CLIs contra sequências ANSI e HTTP sem TLS) e, em `spec/fluxo/`, o **teste de fluxo do desafio**. Ele percorre a Parte 1 e a Parte 2 do enunciado num cenário único com dois clientes e confere a lista de entregáveis, incluindo que a spec foi escrita antes do código. A suíte também roda os evals como gate: se **um único** caso de eval falhar, ela quebra (mínimo 100%).

```bash
bin/rails evals:run
```

O CI padrão do Rails 8.1 roda tudo de uma vez: estilo (rubocop omakase), auditoria de gems, Brakeman, `zeitwerk:check` e a suíte com os evals.

```bash
bin/ci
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

## Administração: painel do cliente e backoffice

Desde a versão 1.1 (especificação no [SDD §14](docs/SDD.md)). Com o ambiente de pé:

| Tela | Endereço | Quem entra | Credencial de demo |
|---|---|---|---|
| **Painel da empresa** | http://localhost:3100/painel/index.html | Admin do tenant (ou operador em acesso assistido) | `vertice-ana-token` ou `acme-diego-token` |
| **Backoffice da plataforma** | http://localhost:3100/backoffice/index.html | Operadores da plataforma: `ops` (altera) e `support` (só lê) | Chave `opk-demo-olivia` (ops) ou `opk-demo-sergio` (support) + código MFA |

Código MFA de demo: `make otp` (ou `bin/rails platform:otp SECRET=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP`). Em uso real, o operador é criado com `bin/rails platform:operator NAME=... EMAIL=... ROLE=ops`, que gera chave e segredo aleatórios e os mostra **uma vez**. O segredo vai para um app autenticador.

### Acessos de demonstração

Todos vêm do seed (`make seed` volta ao estado inicial) e só existem para demo local.

| Quem | Credencial | Onde usar | O que mostra |
|---|---|---|---|
| Ana, admin da Vértice | `vertice-ana-token` | Painel, API, CLIs | Equipes, usuários, plano e restrições, auditoria do tenant |
| Bruno, member da Vértice (Jurídico) | `vertice-bruno-token` | API, `orbita-office` | Pedido comum; não entra no painel (`403`) |
| Carla, member da Vértice (Plataforma) | `vertice-carla-token` | API, `orbita-dev` | Revisão de código roteada para o `orbita-pro` |
| Diego, admin da Acme (Financeiro) | `acme-diego-token` | Painel, API, CLIs | Orçamento de US$ 0,02: aviso e bloqueio em 3 pedidos; isolamento (não vê a Vértice) |
| Olivia, operadora `ops` | chave `opk-demo-olivia` + `make otp` | Backoffice | Tudo: evals, ativar, conceder, criar cliente, acesso assistido |
| Sergio, operador `support` | chave `opk-demo-sergio` + `make otp` | Backoffice | Só leitura e acesso assistido; botões de escrita respondem `403` |

- O código MFA muda a cada 30 s e **não pode ser reutilizado**: rode `make otp` na hora de entrar. Os dois operadores de demo usam o mesmo segredo, mas cada um consome o próprio código.
- Depois de 5 logins errados (ou certos) em 1 minuto no mesmo IP, o backoffice responde `429`: espere 1 minuto.
- O token `imp_…` gerado no acesso assistido (aba **Clientes**) abre o painel do cliente em modo só leitura, com faixa de aviso, sem o conteúdo dos pedidos.
- O Docker publica a porta só em `127.0.0.1`: as credenciais acima são públicas, então o ambiente não fica acessível pela rede.
- Saúde do servidor: `GET http://localhost:3100/up` (sem token).

### Roteiro de demonstração do backoffice (~2 min)

O seed já traz o candidato `orbita-pro-2` (nível pro, **em teste**, mais caro que o `orbita-pro`), pronto para mostrar o ciclo de um modelo novo:

1. Entre no backoffice como Olivia. A aba **Visão geral** mostra custo do mês por cliente e por modelo e os alertas de orçamento.
2. Aba **Modelos**: clique em **Ativar** no `orbita-pro-2` → recusado (`422`), porque ainda não há eval aprovado.
3. Clique em **Rodar evals** → 100%, aprovado. Agora **Ativar** funciona.
4. Aba **Clientes**: marque o `orbita-pro-2` no plano da Vértice. Abra um **acesso assistido** com motivo e copie o token `imp_…`.
5. No painel, entre com `vertice-ana-token`: o modelo aparece no plano, e a auditoria mostra o acesso assistido feito pela "Plataforma (Olivia)".
6. Aba **Auditoria** do backoffice: login, eval, ativação, concessão e acesso assistido, cada um com o operador.

Para repetir a demo do zero: `make seed`.

> **Modelos e provedores.** O backoffice gerencia o **catálogo de modelos** (nível, preço, região, situação) e o plano de cada cliente. O provedor por trás de cada modelo é o **adapter**, que fica no código (`app/services/llm_adapters/`). Hoje são dois, `orbita_lite` e `orbita_pro`, ambos simulados, por isso o campo "Adapter" é uma lista fechada. Ligar um provedor real é escrever um adapter novo atrás da mesma interface; o cadastro de provedores com cofre de chaves está em [Melhorias futuras](#melhorias-futuras).

### Backoffice pela API

As rotas `/platform/v1` usam o token da sessão (`ops_…`), obtido no login com a chave do operador e o código MFA:

```bash
OTP=$(make -s otp)
OPS=$(curl -s -X POST http://localhost:3100/platform/v1/sessions \
  -H "Authorization: Bearer opk-demo-olivia" -H "Content-Type: application/json" \
  -d "{\"otp\":\"$OTP\"}" | ruby -E UTF-8 -rjson -e 'puts JSON.parse($stdin.read)["token"]')
```

```bash
curl -s http://localhost:3100/platform/v1/llm_models -H "Authorization: Bearer $OPS"
```

Rodar os evals do candidato (o id vem da listagem):

```bash
ID=$(curl -s http://localhost:3100/platform/v1/llm_models -H "Authorization: Bearer $OPS" \
  | ruby -E UTF-8 -rjson -e 'puts JSON.parse($stdin.read)["data"].find { |m| m["key"] == "orbita-pro-2" }["id"]')
curl -s -X POST "http://localhost:3100/platform/v1/llm_models/$ID/eval_runs" -H "Authorization: Bearer $OPS"
```

A sessão dura 30 min; `DELETE /platform/v1/session` encerra antes.

**Regras principais:**
- **Plano e restrições:** a plataforma **concede** modelos ao tenant (o plano), e o admin do tenant só **restringe**, por equipe ou pessoa (`allow`/`deny`; a regra da pessoa vence a da equipe). Tenant sem concessão não usa modelo nenhum: `403 no_model_allowed`.
- **Roteamento:** o roteador escolhe o nível pela complexidade e, dentro dele, o modelo **permitido** mais barato. Sem modelo permitido no nível, usa o outro e registra `policy_fallback`.
- **Evals como porta:** modelo novo entra `testing`. Só vira `active` com eval aprovado para a configuração atual, e mudar preço, adapter ou nível o devolve a `testing`. `testing` concedido a um tenant funciona como piloto.
- **Backoffice:**
  - login com chave + código MFA (TOTP);
  - sessão de 30 min;
  - código não reutilizável;
  - 5 tentativas por minuto;
  - toda ação na auditoria da plataforma.
- **Acesso assistido:** o operador vê o tenant como admin, **só leitura**, por 1 a 30 min e com motivo obrigatório. Vê metadados (usuários, plano, auditoria, custo), **nunca o conteúdo dos pedidos** (`403 content_restricted`). O cliente vê esse acesso na própria auditoria.
- **Segurança das telas:**
  - HTML + JS sem framework, consumindo só a API;
  - CSP sem script inline;
  - dados escritos só como texto;
  - token em `sessionStorage`, nunca na URL.

| Rota | Quem | O que faz |
|---|---|---|
| `GET /v1/models` | qualquer usuário | Modelos que eu posso usar agora |
| `GET/POST /v1/admin/teams`, `PATCH /v1/admin/teams/:id` | admin | Equipes e orçamento |
| `GET/POST /v1/admin/users`, `PATCH /v1/admin/users/:id`, `POST .../rotate_token` | admin | Usuários: token mostrado uma vez, papel, equipe, desativação |
| `GET /v1/admin/models`, `GET/POST/DELETE /v1/admin/model_policies` | admin | Plano e restrições |
| `POST /platform/v1/sessions`, `GET/DELETE /platform/v1/session` | operador | Login com MFA e logout |
| `GET /platform/v1/overview` | operador | Custo do mês por cliente e modelo, alertas de orçamento |
| `GET/POST/PATCH /platform/v1/llm_models`, `POST .../eval_runs`, `.../activate`, `.../deprecate` | leitura: todos; escrita: ops | Catálogo de modelos |
| `GET/POST /platform/v1/tenants`, `PUT/DELETE .../tenants/:id/grants/:model_id` | leitura: todos; escrita: ops | Clientes e plano |
| `POST /platform/v1/tenants/:id/impersonations`, `DELETE /platform/v1/impersonations/:id` | operador | Acesso assistido |
| `GET /platform/v1/audit_logs` | operador | Auditoria da plataforma |

## Telas e demonstração

Capturas do ambiente de demonstração (`make start` + seed), depois de alguns pedidos pelas CLIs. As telas só consomem a API: tudo o que aparece aqui também pode ser feito por `curl`.

### Órbita Office e Órbita Dev (CLIs)

Resumo de e-mail com dados pessoais: o modelo recebe `[EMAIL_1]` e `[CPF_1]`, nunca o dado real, e o rodapé mostra isso ao usuário.

```text
$ ORBITA_TOKEN=vertice-bruno-token bin/orbita-office resumir exemplos/email-cliente.txt
Resumo: Oi, pessoal. O cliente Carlos Souza ([EMAIL_1], CPF [CPF_1]) aprovou o escopo da fase 2.

Ações:
- [ ] Precisamos enviar o cronograma atualizado até sexta.
- [ ] A Paula deve confirmar a equipe alocada até quarta.

-- modelo orbita-lite · custo US$ 0.000121 · 2 dado(s) pessoal(is) mascarado(s) antes do envio · orçamento 0.0% usado (US$ 0.000121 de 10.000000, ok)
```

Revisão de diff antes do PR: o roteador manda para o modelo caro, que acha os problemas.

```text
$ git diff main | ORBITA_TOKEN=vertice-carla-token bin/orbita-dev revisar
## Revisão do diff
Linhas: +5 / -1

## Achados
1. Saída de debug esquecida no código (`puts`/`console.log`/`debugger`).
2. Credencial em texto no código; mover para variável de ambiente/cofre.
3. SQL montado com interpolação: risco de SQL injection; usar parâmetros.

## Veredito
Ajustar os achados antes de abrir o PR.

-- modelo orbita-pro · custo US$ 0.003470 · orçamento 0.0% usado (US$ 0.003470 de 50.000000, ok)
```

Orçamento da Acme (US$ 0,02): o 1º pedido passa, o 2º passa com aviso, o 3º é bloqueado antes de chamar o modelo.

```text
$ for i in 1 2 3; do ORBITA_TOKEN=acme-diego-token bin/orbita-dev revisar < exemplos/pr-busca.diff; done
aviso: Saldo restante (US$ 0.013060) não cobre outro pedido como este.
bloqueado: Este pedido pode custar até US$ 0.016070 e passaria do limite da equipe Financeiro (restam US$ 0.013060).
orçamento: 34.7% usado (US$ 0.006940 de 0.020000)
```

### Backoffice da plataforma

Login com chave do operador + código MFA (TOTP). Sessão de 30 min.

![Login do backoffice](docs/img/backoffice-login.png)

**Visão geral:** custo do mês por cliente e por modelo, e alertas de orçamento.

![Visão geral do backoffice](docs/img/backoffice-visao-geral.png)

**Modelos:** catálogo com nível, preço, região e situação. O `orbita-pro-2` está em teste: só pode ser ativado depois de passar nos evals.

![Catálogo de modelos](docs/img/backoffice-modelos.png)

**Clientes:** plano de cada cliente (modelos concedidos), acesso assistido com motivo e prazo, e criação de cliente.

![Clientes e planos](docs/img/backoffice-clientes.png)

**Auditoria da plataforma:** toda ação de operador, com quem, quando e o quê.

![Auditoria da plataforma](docs/img/backoffice-auditoria.png)

### Painel da empresa (admin do cliente)

**Equipes:** orçamento do mês, gasto e situação de cada equipe.

![Equipes e orçamento](docs/img/painel-equipes.png)

**Usuários:** papel, equipe, desativação e troca de token (o token novo aparece uma vez só).

![Usuários](docs/img/painel-usuarios.png)

**Modelos e políticas:** o plano que a plataforma concedeu e as restrições por equipe ou pessoa. O cliente só restringe, nunca amplia.

![Modelos e políticas](docs/img/painel-modelos.png)

**Auditoria:** só metadados (quem, ação, modelo, custo, motivo do roteamento), sem o conteúdo dos pedidos. O acesso da plataforma aparece aqui, com o motivo.

![Auditoria do cliente](docs/img/painel-auditoria.png)

**Acesso assistido:** o operador vê o painel em modo só leitura, com a faixa de aviso e sem formulários de escrita.

![Painel em acesso assistido](docs/img/painel-acesso-assistido.png)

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
app/controllers/v1 requests, budget, audit_logs, models; v1/admin (administração do tenant)
app/controllers/platform/v1  backoffice: sessões MFA, overview, catálogo, clientes, concessões, acesso assistido
public/painel, public/backoffice, public/ui   telas (HTML + JS, só consomem a API)
app/services/llm_adapters/ orbita_lite, orbita_pro (preço e resposta simulada)
lib/evals/         runner, verificações e relatório dos evals
evals/cases.yml    casos de eval
clients/orbita/    cliente HTTP e CLIs (só stdlib, sem Rails)
bin/orbita-*       executáveis das CLIs
exemplos/          e-mail e diff usados na demo
spec/              testes (RSpec): models, services, requests, evals, clients, fluxo
script/demo.sh     demo da apresentação (6 passos)
script/e2e.sh      e2e contra o servidor rodando
docs/              SDD, arquitetura, protótipos, roadmap, uso de IA, roteiro da apresentação; img/ com as capturas das telas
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
- **SSO e faturamento:** fora do núcleo pedido; estão no roadmap. O painel admin, o backoffice e a gestão de tenants entraram na v1.1, com MFA próprio (TOTP) no lugar do SSO.
- **Row-Level Security, trigger de imutabilidade da auditoria, reserva de custo:** reforços do plano 1→20 clientes (ARQUITETURA §6).
- **Interface gráfica:** os protótipos são CLIs, como o enunciado permite; o fluxo está nos diagramas.

## Melhorias futuras

> Seção em aberto: os itens entram aqui à medida que forem discutidos e decididos.
>
> Princípio dos itens de administração: a **regra fica no Gateway** (API de administração) e as telas apenas a consomem. Nenhuma tela acessa o banco direto, para não contornar isolamento e auditoria. Os seis primeiros itens foram entregues na v1.1, nessa ordem. As telas são HTML + JS sem framework, servidas pelo próprio Gateway; separá-las num app Rails com Hotwire (ou React) faz sentido quando crescerem.

| Melhoria | Motivo | Prioridade | Status |
|---|---|---|---|
| **Catálogo de modelos e variantes** no banco: fornecedor, versão, preço, contexto, região dos dados, situação (ativo / em teste / desativado). Adapters leem o preço do catálogo. | Modelos e preços estavam fixos no código; trocar ou desativar versão exigia deploy. | Alta | **Entregue (v1.1)** |
| **Políticas de acesso a modelos** por tenant, com ajuste por equipe e usuário (o mais específico vale). O roteador escolhe só entre os permitidos; sem modelo permitido → erro claro. Mudanças auditadas. | Contrato e LGPD (fornecedor/região por cliente), custo por plano, lançamento gradual de versões. | Alta | **Entregue (v1.1)**; modelo padrão por tarefa ficou de fora (o roteador escolhe o mais barato do nível) |
| **Evals como porta de entrada:** modelo novo só fica ativo no catálogo se passar nos evals. | Reaproveita o harness atual; impede ativar modelo que piora a qualidade. | Média | **Entregue (v1.1)** |
| **API de administração** no Gateway (`/v1/admin` e `/platform/v1`) com a regra "o cliente restringe, nunca amplia além do plano". | A regra fica num lugar só, valendo para tela, CLI e automação; testável com os request specs de isolamento. | Alta | **Entregue (v1.1)** |
| **Painel do cliente** (admin do tenant): equipes, usuários, orçamentos, modelos liberados dentro do plano, auditoria e consumo. Só os dados do próprio tenant. | É o que o cliente usa no dia a dia e o que vende; antes a administração era por seed e console. | Média | **Entregue (v1.1)**: `/painel` |
| **Backoffice da plataforma** (equipe da ADB): catálogo, tenants e planos, custo e uso de todos os clientes, alertas. Login separado com MFA, perfis de acesso (suporte só lê, operação altera), auditoria de toda ação, "entrar como o cliente" só explícito, com prazo e registrado. | Visão de todos os clientes num lugar só; é o ponto mais sensível, por isso o desenho de segurança vem junto. | Média | **Entregue (v1.1)**: `/backoffice`, MFA por TOTP |
| **SSO para operadores e admins** (OIDC/SAML com o provedor do cliente e da ADB) | O MFA próprio resolve o MVA, mas empresa grande exige SSO e desligamento centralizado. | Média | Proposta |
| **Alertas ativos** (e-mail/Slack) quando equipe entra em aviso ou bloqueio | Hoje o alerta só aparece no backoffice. | Média | Proposta |
| **Cadastro de provedores no backoffice** (fornecedor, endpoint, chave em cofre com rotação) ligado aos adapters | Hoje o provedor de cada modelo é um adapter no código, e os dois são simulados. Com modelos reais, a operação precisa trocar chave e endpoint sem deploy. | Média | Proposta |
| _(próximos itens a definir)_ | | | |
