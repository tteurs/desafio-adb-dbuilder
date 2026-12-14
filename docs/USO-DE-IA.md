# Registro de uso de IA

> Mantido **durante** o trabalho, não reconstruído no fim. Cada entrada: o que pedi, o que a IA entregou, o que eu revisei/corrigi e por quê.

**Ferramenta:** Claude Code (Claude Opus 5.5), no terminal/app desktop, com acesso ao repositório local.
**Regra que segui:** a IA propõe, eu decido. Nada entra sem eu conseguir explicar ao vivo.

## Entradas

### 10/12/2026 — Bloco 0: SDD
- **Pedido:** rascunho de `docs/SDD.md` a partir do enunciado e das decisões já tomadas (Rails API + Postgres, modelos simulados, CLIs).
- **IA entregou:** modelo de dados, contratos da API, regra de complexidade com pesos, política de orçamento com lock por equipe, formato de auditoria, regra de PII, plano de testes e evals.
- **Revisão / correções:** _(preencher após a revisão do Matheo)_
  - [ ] Conferir se os pesos da complexidade fazem sentido nos exemplos dos evals.
  - [ ] Validar a escolha de 402 vs 429 para orçamento estourado.
  - [ ] Confirmar a separação conteúdo (`ai_requests`) × metadados (`audit_logs`).
- **Erro pego na revisão:** o link interno para o "Registro de mudanças" apontava para a seção errada depois de uma renumeração; corrigido.

### 10/12/2026 — Bloco 1: scaffold e Gateway funcional
- **Pedido:** implementar o SDD aprovado (Rails 8.1 API-only, Postgres, RSpec).
- **IA entregou:** migrations, models, serviços (`PiiMasker`, `Router`, `BudgetStatus`, `LlmAdapters`, `ProcessAiRequest`), controllers `/v1`, seed e 32 testes.
- **Erros que a própria execução pegou e foram corrigidos:**
  1. **Recursão infinita em `Money.format`:** o método chamava `format`, que dentro do módulo é ele mesmo. Troquei por `Kernel.format`.
  2. **Encoding:** um prompt chegou como ASCII-8BIT e quebrou a normalização de acentos do roteador. Agora força UTF-8 e recusa entrada inválida com 422.
  3. **Regex de debug pegava a letra `p` solta** (`\bp\b`) e marcava texto comum como "debug esquecido". Removi o `p`.
  4. **Teste de concorrência que não testava nada:** a primeira versão passava com e sem o lock. Primeiro o limite comportava os dois pedidos; depois as threads nem chegavam a se sobrepor. Corrigido com um limite calculado para caber um pedido só e um modelo "lento" no teste. **Confirmado removendo o `lock!`: o teste falha 3 de 3.**
  5. **Teste de aviso de orçamento mal montado:** o limite escolhido bloqueava em vez de avisar, porque a estimativa conta 500 tokens de saída. Reescrito partindo de 85% já gasto.
- **Lição:** teste de concorrência gerado por IA precisa da prova inversa (quebrar o código e ver o teste falhar). Sem isso, um teste verde não prova nada.

### 11/12/2026 — Regra de processo: commit e teste passo a passo
- **Decisão do Matheo:** cada etapa vira um commit local próprio e só é commitada com specs RSpec verdes, cobrindo testes unitários e testes do modelo de negócio. Registrado em `CLAUDE.md`.
- **Correção de rumo:** o Bloco 1 tinha saído num commit único de 83 arquivos e sem specs de model. Não reescrevi o histórico (seria maquiar o processo). Daqui em diante, um commit por passo.
- **Lacuna fechada em seguida:** specs unitários de `User`, `Team`, `AiRequest` e `AuditLog` (13 novos, total 45). Prova inversa: com a validação "equipe do mesmo tenant" desligada, o spec correspondente falha.

### 11/12/2026 — Bloco 2: evals
- **Pedido:** harness de evals do SDD §10.2, com cada passo testado e commitado.
- **IA entregou:** `Evals::Checks`, `Evals::Runner` (roda pelo `ProcessAiRequest` real, numa transação desfeita), `Evals::Printer`, 12 casos em `evals/cases.yml`, `bin/rails evals:run` e o gate `spec/evals/suite_spec.rb`.
- **O que os evals pegaram no código que a própria IA tinha escrito no Bloco 1** (baseline de 66,7%):
  1. **Pesos do roteador:** o Dev, que é o fluxo principal, mandava revisão de diff curta para o modelo barato. Os pesos do SDD pareciam razoáveis no papel, e os 32 testes unitários passavam, porque testavam a regra e não o resultado para o usuário.
  2. **Regex de SQL injection** que não pegava o caso mais comum (`where("name = '#{...}'")`).
  3. **Resumo do Office sem ações e prazos**, que era justamente a promessa do fluxo.
- **Decisão minha, não da IA:** não ajustar os casos para passar. A falha `office-pergunta-com-raciocinio` ficou registrada como limite conhecido da heurística, em vez de forçar mais um ajuste de peso que quebraria outros casos.
- **Prova inversa:** com o peso antigo do roteador, o gate cai para 75% e a suíte quebra.

### 11/12/2026 — Bloco 3: protótipos, arquitetura, roadmap, README
- **Pedido:** CLIs do Office e do Dev sobre o Gateway, fluxos em Mermaid, arquitetura, roadmap e instruções. Cada passo com specs e commit próprio.
- **IA entregou:** cliente HTTP só com stdlib e transporte injetável. Nos specs, as CLIs rodam contra o app Rails em memória, ou seja, são testes ponta a ponta sem subir servidor. Também `orbita-office`, `orbita-dev`, `docs/PROTOTIPOS.md`, `docs/ARQUITETURA.md`, `docs/ROADMAP.md` e o README.
- **O que só apareceu rodando de verdade contra o servidor** (os specs estavam verdes):
  1. **Acentos quebravam a CLI** com o terminal em US-ASCII. Os specs passavam porque o `StringIO` já vinha em UTF-8.
  2. **Bloqueio sem aviso:** a equipe com orçamento pequeno foi bloqueada com 69% de uso, status `ok` e mensagem "esgotado". O bloqueio usa o pior caso do próximo pedido, e o aviso só olhava o gasto. Foi uma falha de desenho no SDD que eu (IA) escrevi e que nenhum teste cobria. Agora o 402 diz por quê, e há aviso antecipado.
  3. **`explicar` citava o comentário** em vez do código.
- **Erros meus nos testes, corrigidos antes de commitar:** um spec de aviso usava um limite que não provocava o caso; um caso de eval usava `must_not_include`, que também procura no texto enviado ao modelo. A resposta estava certa e o caso, errado. Corrigi o caso e registrei aqui, em vez de mexer no harness para acomodar.
- **Validação das instruções:** clonei o repositório numa pasta limpa, rodei `bin/setup`, a suíte e os evals contra bancos descartáveis. Tudo passou sem a `master.key`, que não é versionada.
- **Lição:** teste em memória não substitui rodar o produto como o usuário roda. Os três achados vieram de 10 minutos usando as CLIs.

### 11/12/2026 — Revisão final contra o enunciado original (.docx)
- **Pedido:** conferir se o documento do desafio está todo coberto, corrigir o que faltasse e criar um teste de fluxo.
- **Comparação:** o .docx bate com `DESAFIO.md`. Todos os itens das Partes 1, 2 e 3 e da lista "O que entregar" estão cobertos. O ponto mais fraco é o "Dev com agentes": o protótipo é de revisão, sem agente. Agora a justificativa está explícita em PROTOTIPOS, e agentes estão na Fase 4.
- **O que a revisão achou e foi corrigido:**
  1. **Ruby 4.0.5 com CVE crítico** (execução remota de código), apontado pelo brakeman que o próprio Rails instala. Atualizado para 4.0.10 e fixado no projeto; specs, evals, rubocop e brakeman limpos.
  2. **CLI mostrava "ok" ao lado de "bloqueado"**: confuso justamente no momento da demo.
  3. **Bug nos testes que eu (IA) escrevi no Bloco 1:** `let(:json)` memoriza a primeira resposta. Em exemplos com várias requisições, as checagens seguintes comparavam a resposta antiga; o filtro por período da auditoria, por exemplo, não era testado de verdade. Ao trocar por um método, a suíte continuou verde, então o código estava certo e o teste é que não provava. Achei ao escrever o teste de fluxo, que caiu no mesmo erro.
  4. Documentos com números e versões desatualizados (SDD, README, arquitetura).
- **Teste de fluxo (`spec/fluxo/desafio_spec.rb`):** cenário único com dois clientes, pela API e pelas duas CLIs, com um bloco por requisito do enunciado. Varre o banco inteiro atrás do CPF e do e-mail originais. Prova inversa feita três vezes: quebrando o isolamento, a máscara e o custo na auditoria, o teste falha.
- **Checklist dos entregáveis (`spec/fluxo/entrega_spec.rb`):** confere cada item de "O que entregar" e, pelo histórico do git, que o SDD (`3bee9ab`) entrou antes do primeiro código (`5c087de`).

### 11/12/2026 — Evals a 100% e ambiente Docker
- **Pedido do Matheo:** todos os evals passando, com 100% garantidos, e o projeto em Docker com Makefile para subir, parar e recriar o ambiente.
- **Evals:** a falha que eu tinha mantido de propósito (`office-pergunta-com-raciocinio`) foi resolvida sem o atalho que eu mesmo tinha rejeitado. As palavras de raciocínio agora pesam pela **origem** do texto: 0,40 em pergunta, 0,15 em resumo e revisão. Antes da correção, escrevi o caso de eval que **pega o atalho** (resumo longo com "análise" precisa continuar no modelo barato).
  - **Erro meu no caso:** a primeira versão era curta demais e o atalho passava nela (nota 0,497 contra o corte de 0,50). Só percebi porque rodei a prova inversa. Alonguei o texto, e agora o atalho falha nesse caso.
  - **Bug antigo revelado:** "por que" casava com "por **que**stões", porque a busca era por pedaço de texto e não por palavra. Corrigido com palavra inteira, aceitando variações. O falso positivo estava lá desde o Bloco 1.
  - **Erro meu no spec:** comparei frases de tamanhos diferentes, e o tamanho também pesa na nota. Troquei por tolerância.
  - O mínimo dos evals subiu para **100%**: um caso falhando quebra a suíte.
- **Docker:** `Dockerfile` de desenvolvimento (Ruby 4.0.10), `docker-compose.yml` (Postgres 16 + Gateway na porta 3100, código montado ao vivo), `bin/docker-entrypoint` e `Makefile` (`start`, `stop`, `restart`, `recreate`, `test`, `evals`, `demo`, `lint` e utilitários).
  - **Verificado:** `make recreate` do zero; dentro do container, 99 specs, evals 100%, rubocop e brakeman limpos e a demo completa; a CLI no host contra a porta 3100. Também o ciclo de vida: `stop` + `start` mantêm os dados, `recreate` zera e refaz o seed.
  - **Tropeço de ambiente:** o OrbStack estava fechado, e depois ficou alguns minutos sem responder. Os comandos `docker` travavam sem erro. Não reiniciei sem perguntar, porque isso derrubaria containers do Matheo; o daemon voltou sozinho.

### 11/12/2026 — Comandos de teste no Makefile
- **Pedido:** um comando para a suíte completa e um para o end-to-end.
- **Entregue:** `make test` (suíte completa, já existia, agora com a descrição explícita), `make e2e` e `make test-all` (suíte + e2e + evals + lint).
- **E2E de verdade:** `script/e2e.sh` roda as CLIs e a API contra o servidor de pé. Diferente do `spec/fluxo`, que chama o app em memória, aqui passam rede, Puma e banco de desenvolvimento. São 17 checagens com código de saída e texto esperado. Prova inversa: com o isolamento quebrado no controller, o e2e falha ("Vértice não lê pedido da Acme") e o `make` sai com erro.
- **Erro meu pego no teste:** o `make help` filtrava alvos só com letras e hífen, e o `e2e` (tem dígito) sumia da lista.

### 11/12/2026 — v1.1: administração completa (catálogo, políticas, painel, backoffice)
- **Pedido do Matheo:** implementar tudo o que discutimos para a administração (catálogo de modelos, políticas por cliente/equipe/usuário, evals como porta, API de admin, painel do cliente, backoffice), com testes e segurança.
- **Como trabalhamos:**
  - Spec primeiro (SDD §14, commit `3be09cf`).
  - Depois um commit por passo, cada um com specs e prova inversa: catálogo → políticas → evals como porta → API de admin → operadores com MFA → API do backoffice e acesso assistido → telas → e2e e docs.
- **Decisões minhas, registradas no SDD/ARQUITETURA:**
  - negar por padrão;
  - "o cliente só restringe";
  - status do modelo nunca por PATCH;
  - MFA próprio por TOTP em vez de SSO (sem gem; testado com os vetores oficiais da RFC 6238);
  - telas sem framework e servidas pelo Gateway;
  - acesso assistido só de leitura e visível na auditoria do cliente.
- **Erros que os testes pegaram (meus, não do código de produção):**
  - Duas vezes o `let` preguiçoso do RSpec criou o tenant **depois** do modelo de teste, e a fábrica concedeu o modelo novo também. O primeiro caso mostrou um problema real de regra: conceder "tudo que é roteável" entregava modelos piloto a todo tenant novo. Corrigido para conceder só `active` (SDD §15).
  - O inicializador de criptografia consultava `ActiveRecord::Encryption.config.primary_key`, que **lança erro** quando a chave falta, em vez de devolver vazio. O `db:migrate` quebrou, e troquei para checar as credentials.
  - O Brakeman apontou `role` em atribuição em massa. Era intencional e validado, mas deixei a atribuição explícita.
  - Um parêntese faltando no JS do painel passou nos specs e só apareceu no navegador ("Carregando…" para sempre). Agora o spec das telas roda `node --check` em todo JS.
  - Também no navegador apareceu um "null" solto: o helper de montagem não filtrava filhos nulos.
  - No script de e2e, `#{1}` dentro do bash virou comentário Ruby; era `$1`.
  - O e2e rodado duas vezes no mesmo minuto bateu no limite de login (5/min): era a proteção funcionando. Ficou documentado no script.
  - Um commit saiu com infração do rubocop (linha em branco no seed). Como ainda não tinha sido enviado, corrigi com `--amend`.
- **Verificação:**
  - suíte completa verde;
  - provas inversas de cada regra crítica (isolamento, papel, plano, políticas, porta de evals, MFA, reuso de código, expiração de sessão, support sem escrita, acesso assistido só leitura, CSP e `innerHTML`);
  - e2e contra o servidor no Docker;
  - fluxo completo nas telas pelo navegador: login MFA, evals + ativação, concessão, acesso assistido e painel só leitura.

### 14/12/2026 — revisão de segurança e padrões Rails
- **Pedido do Matheo:** revisar o projeto inteiro por falhas de segurança, referências cruzadas entre clientes e injeções, sem vazamento de dados nem uso indevido dos ambientes e LLMs de cada cliente; depois, conferir os padrões da comunidade Rails.
- **Como revisei:**
  - varredura de padrões perigosos (SQL montado com interpolação, `constantize`, `send`, `html_safe`, `permit!`) e `bundle-audit`: nada encontrado;
  - leitura de cada controller atrás de busca fora do tenant;
  - conferência dos logs reais do servidor, da configuração de produção, do Docker, do seed e das CLIs.
- **O que a IA (eu) deixou passar durante o desenvolvimento, e a revisão pegou:**
  - **O mais grave:** o log do Rails gravava o `prompt` antes do mascaramento. Confirmei no log do Docker: CPF e e-mail do cliente em claro. Todos os testes de PII olhavam banco e modelo, nenhum o log. Corrigido com o filtro de parâmetros e um spec que faz o pedido e confere o que vai para o log.
  - O acesso assistido lia o conteúdo dos pedidos (mascarado). Eu tinha registrado isso como ressalva em vez de corrigir; agora é `403 content_restricted`.
  - Política em modelo fora do plano dava `422` e inexistente dava `404`: dava para mapear o catálogo e os pilotos de outros clientes. Agora os dois são `404`, com a mesma resposta.
  - CLIs escreviam a resposta crua no terminal (sequências ANSI vindas de um diff ou e-mail) e mandavam o token por `http://` para qualquer servidor.
  - Docker em `0.0.0.0` com credenciais de demo públicas; seed sem trava de produção; regex sem limite de tempo.
- **Padrões Rails:** já usava rubocop omakase, Brakeman, bundler-audit e Zeitwerk. O `bin/ci` (padrão do Rails 8.1) não rodava os testes; agora roda. Extraí `TokenDigest` (o mesmo SHA-256 estava em três models) e `ApiErrors` (formato de erro duplicado nos dois controllers base).
- **Verificação:** cada correção com spec e prova inversa (quebrei de propósito e o spec falhou, 6 provas), suíte com 212 specs verde, `bin/ci` verde, e a porta do Docker testada pela rede local (recusada) e pela própria máquina (200).
- **Ficou registrado como risco aceito, com o sinal de quando reforçar (ARQUITETURA §6):** limite de login na memória de cada processo e sem limite de requisições por usuário (o orçamento limita custo, não carga).


### 14/12/2026 — capturas das telas e preparação para tornar o repositório público
- **Capturas:** as imagens do README saíram de um script com Chrome headless que entra pelas telas com sessão real (chave + MFA pela API), depois de pedidos reais pelas CLIs. Nada foi montado à mão.
- **Antes de publicar:** procurei segredos e dados pessoais em todo o histórico, não só nos arquivos atuais. Não havia segredo (a `master.key` nunca foi versionada), mas havia dados pessoais: o briefing pessoal do processo seletivo, o nome da recrutadora e a origem do arquivo do enunciado, e o e-mail pessoal nos commits.
- **O que fiz, com aprovação do Matheo:** backup completo (`git bundle`), reescrita do histórico removendo esses dados e trocando o e-mail pelo endereço `noreply` do GitHub, recriação das tags `v1.0` e `v1.1` e atualização das referências a commits nesta documentação (os hashes mudaram).
