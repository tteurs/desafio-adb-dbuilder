# Arquitetura da Órbita

> A fatia construída aqui é o **Gateway** (ver [SDD](SDD.md)). Este documento desenha a Órbita completa, as três frentes, e diz o que é compartilhado, o que é específico, o que deixei simples de propósito e quando reforçar.

## 1. Visão geral

```mermaid
flowchart TB
  subgraph Frentes["Frentes (específico de cada uma)"]
    direction LR
    subgraph OF["Órbita Office"]
      OF1[Web / add-in de e-mail e docs]
      OF2[Modelos de tarefa:<br/>resumir, redigir, perguntar]
      OF3[Conectores: e-mail, drive,<br/>base de conhecimento - RAG]
    end
    subgraph DV["Órbita Dev"]
      DV1[CLI / IDE / bot de PR]
      DV2[Agentes com ferramentas<br/>em sandbox]
      DV3[Índice do código<br/>e do repositório]
    end
  end

  subgraph Plataforma["Plataforma compartilhada"]
    direction LR
    ID[Identidade<br/>SSO/OIDC, SCIM, papéis]
    CL[Clientes<br/>tenants, equipes, planos,<br/>orçamentos, faturamento]
    subgraph GW["Gateway"]
      direction TB
      G1[Autenticação e escopo do tenant]
      G2[Mascaramento de PII]
      G3[Roteador custo × complexidade]
      G4[Orçamento: aviso e bloqueio]
      G5[Adapters de modelo]
      G6[Auditoria append-only]
    end
    OB[Observabilidade<br/>logs, métricas, traces,<br/>custo por tenant]
    EV[Avaliação de qualidade<br/>evals offline + amostragem online]
  end

  subgraph Prov["Provedores de modelo"]
    direction LR
    P1[Modelo barato]
    P2[Modelo caro]
    P3[Modelo on-prem / do cliente]
  end

  OF1 & DV1 --> G1
  ID -.-> G1
  CL -.-> G4
  G1 --> G2 --> G3 --> G4 --> G5
  G5 --> P1 & P2 & P3
  G5 --> G6
  GW -.-> OB
  GW -.-> EV
```

**Regra de ouro:** nenhuma frente fala com um provedor de modelo direto. Tudo passa pelo Gateway. É isso que garante que governança (quem usa, quanto custa, que dado sai) vale igual para Office, Dev e qualquer frente futura.

## 2. O que é compartilhado e o que é específico

| Camada | Compartilhado (plataforma) | Office | Dev |
|---|---|---|---|
| **Identidade** | SSO/OIDC do cliente, papéis (member/admin), tokens de serviço | Usuário final de áreas de negócio | Desenvolvedor + identidade de **agente** (age em nome de alguém, com escopo menor) |
| **Clientes** | Tenant, equipes, plano, orçamento, faturamento | — | — |
| **Gateway** | PII, roteamento, orçamento, adapters, auditoria | Modelos de tarefa (prompts de resumir/redigir) | Tarefas de código; limites por agente (passos, custo por tarefa) |
| **Dados/contexto** | Política de retenção, isolamento por tenant | Conectores de e-mail/drive, RAG na base de conhecimento | Índice do repositório, diff, CI |
| **Observabilidade** | Logs estruturados, métricas, traces, custo por tenant/equipe | Adoção por área | Tempo de revisão, PRs com achados |
| **Avaliação de qualidade** | Harness de evals, gate de regressão, amostragem online | Casos de resumo/redação | Casos de revisão/explicação; evals de agente (tarefa concluída?) |
| **Interface** | — | Web, add-in | CLI, IDE, bot de PR |

## 3. O que existe nesta entrega

| Componente | Estado |
|---|---|
| Gateway: multi-tenant, PII, roteador, orçamento, auditoria, adapters simulados | **Funcional**, com testes e evals (100%) |
| Catálogo e plano (v1.1) | Modelos no banco (preço, nível, região, status), concessão por tenant, políticas por equipe/usuário, evals como porta de ativação. |
| Identidade | Token por usuário (digest SHA-256), papéis member/admin, desativação e troca de token. Operadores da plataforma com MFA (TOTP) e perfis `support`/`ops`. Sem SSO. |
| Clientes | API de admin do tenant (`/v1/admin`) e backoffice (`/platform/v1`): criar cliente, plano, acesso assistido. Telas `/painel` e `/backoffice`. Sem faturamento. |
| Observabilidade | Só auditoria + logs padrão do Rails. |
| Avaliação de qualidade | Harness de evals + gate no RSpec. |
| Office / Dev | CLIs de protótipo (ver [PROTOTIPOS](PROTOTIPOS.md)). |

## 4. Decisões principais e o que troquei por elas

| Decisão | Ganho | O que troquei |
|---|---|---|
| **Uma stack: Rails API + Postgres** | Domínio forte do time (e meu, para defender), produtividade alta em backend multi-tenant, um só deploy | Ecossistema de IA do Python (SDKs, evals, tokenizers). Ver §7 sobre quando trazer Python. |
| **Banco compartilhado com `tenant_id`** em vez de schema/banco por tenant | Uma migração, um pool, simples de operar com poucos clientes | Isolamento depende da aplicação; um `where` esquecido vaza. Mitigação: escopo sempre a partir de `Current.tenant`, teste de isolamento obrigatório, RLS no plano 1→20. |
| **Tenant vem do token**, nunca do corpo | Impossível pedir dado de outro tenant mudando um campo | Um token por usuário (sem trocar de tenant na mesma credencial). |
| **Gasto do mês = `SUM` na hora**, sem saldo materializado | Sem estado duplicado que pode divergir; sempre correto | Custo de consulta cresce com o volume. Índice `(team_id, status, created_at)` segura bem; ver sinal em §6. |
| **Lock na linha da equipe** durante o pedido | Pedidos simultâneos não estouram o orçamento (teste prova, e falha sem o lock) | Pedidos da mesma equipe são serializados, inclusive durante a chamada ao modelo. Aceitável com modelo simulado; com modelo real vira reserva de custo (§6). |
| **Bloqueio pelo pior caso** (estimativa com 500 tokens de saída) | Nunca passa do limite | Com orçamento pequeno bloqueia antes de "parecer" cheio; por isso o aviso extra de saldo insuficiente. |
| **Roteador por heurística explicável** (tamanho, tipo, código, palavras) | Previsível, auditável (`routing_reason` na auditoria), zero custo extra | Palavra-chave tem limites: precisou de peso por tipo de tarefa e casamento por palavra inteira para acertar os 14 evals. Texto ambíguo novo pode errar; o classificador está no roadmap. |
| **Auditoria sem conteúdo**, conteúdo mascarado em outra tabela | Trilha pode ter retenção longa e acesso amplo sem expor dado | Investigar um incidente exige cruzar duas tabelas com permissões diferentes. |
| **PII por regex + dígito verificador** | Rápido, determinístico, sem falso positivo em número qualquer | Não pega nome, endereço, telefone. Sem desmascarar a resposta. |
| **Modelos simulados determinísticos** | Testes e evals rápidos, sem custo, reproduzíveis | Evals medem o pipeline, não a inteligência do modelo. |
| **Plano por concessão + "o cliente só restringe"** (v1.1) | Regra simples de explicar e de testar; o cliente nunca amplia o próprio custo nem o risco contratual | Sem plano como entidade (preço, limites): a concessão faz o papel do plano. Vira tabela quando houver faturamento. |
| **MFA próprio (TOTP, RFC 6238) em vez de SSO** para operadores (v1.1) | Segundo fator já, sem dependência externa; código não reutilizável, sessão de 30 min, limite de tentativas | Desligamento não é centralizado e não há SCIM. SSO segue no §6. |
| **Telas HTML + JS sem framework servidas pelo Gateway** (v1.1) | Zero build, CSP estrita, e a tela não tem regra: só consome a API (as mesmas regras valem para CLI e automação) | Não escala para telas grandes; aí vira app separado (Hotwire ou React). |
| **Acesso assistido somente leitura e registrado no log do cliente** (v1.1) | Suporte consegue ajudar sem pedir token ao cliente, e o cliente vê quem entrou e por quê | Suporte não consegue corrigir dado pelo cliente; isso fica com o admin do cliente. |
| **Recurso de outro tenant responde 404**, não 403 | Não confirma nem que o recurso existe; um único caminho de código (a busca já é escopada pelo tenant) | O suporte do cliente não distingue "não existe" de "não é seu" pela resposta; distingue pela auditoria |
| **Token guardado só como SHA-256**, com prefixo por tipo (`orb_` usuário, `opk_` chave de operador, `ops_` sessão, `imp_` acesso assistido) | Vazamento do banco não entrega token usável; o prefixo diz o que é um token achado num log ou num commit | O token é mostrado uma vez só: perdeu, gera outro. SHA-256 sem sal basta porque o token é aleatório e longo (não é senha) |
| **Evals com mínimo 100% e dentro do RSpec** | Regressão de qualidade quebra a suíte como um bug; não depende de alguém rodar a task | Com 14 casos, qualquer falha derruba o build. Com casos reais e modelo real, o mínimo vira uma faixa por categoria |
| **Ativação de modelo exige eval aprovado para a configuração atual** (impressão digital de adapter, nível e preços; mudou, volta a `testing`) (v1.1) | Não existe atalho: nem PATCH de status, nem troca de preço depois de aprovado | Toda mudança de preço exige rodar os evals de novo (segundos hoje; com modelo real, custo e tempo) |
| **Política que esvazia um nível cai no outro nível** (`;policy_fallback` no motivo), em vez de erro (v1.1) | O usuário continua trabalhando, e o motivo registrado explica por que o modelo não é o esperado | Um pedido complexo pode ir para o modelo barato. Erro (`403 no_model_allowed`) só quando nada é permitido |
| **Login de operador: mesma mensagem para chave ou código errado + 5 tentativas/min por IP** (v1.1) | Não revela qual dos dois fatores acertou; força bruta no código de 6 dígitos fica inviável | Operador que erra o código precisa esperar 1 minuto depois de 5 tentativas |
| **Segredo do MFA cifrado no banco, com chaves derivadas do `secret_key_base`** quando não há credenciais configuradas (v1.1) | Funciona no clone do repositório e no Docker sem passo extra, e o segredo não fica legível no banco | Trocar o `secret_key_base` invalida os segredos (operadores recadastram o MFA). Em produção, chaves próprias nas credenciais ou num cofre |

## 5. O que deixei simples de propósito (MVA)

- **Autenticação por token estático** no lugar de SSO.
- **Mês-calendário em UTC** para orçamento, sem fuso por tenant e sem rollover.
- **`SUM` na hora** em vez de contador de saldo.
- **Chamada ao modelo síncrona e dentro do lock.**
- **Regex para PII**, sem NER.
- **Heurística no roteador**, sem classificador.
- **Auditoria imutável só na aplicação** (`readonly?`), sem trigger no banco.
- **Sem cache, sem fila, sem streaming, sem retry/fallback entre provedores.**
- **Paginação por offset** na auditoria.

Tudo isso está atrás de uma interface pequena (`PiiMasker`, `Router`, `BudgetStatus`, `LlmAdapters`, `ProcessAiRequest`), então trocar a implementação não muda a API.

## 6. De 1 para 20 clientes: o que reforçar e qual sinal indica a hora

| Reforço | Sinal de que chegou a hora |
|---|---|
| **Row-Level Security no Postgres** (defesa em profundidade do isolamento) | Primeiro cliente externo assinando contrato, ou o 2º desenvolvedor mexendo em consultas. Isolamento não espera incidente. |
| **SSO/OIDC + SCIM** | Cliente com mais de ~50 usuários, ou exigência do jurídico do cliente (quase sempre no 1º contrato enterprise). |
| **Reserva de custo** (reserva o estimado, solta o lock, chama o modelo, acerta a diferença) | p95 de latência de pedidos da mesma equipe subindo por espera de lock, ou primeiro modelo real com latência de segundos. |
| **Saldo materializado** (contador por equipe/mês, reconciliado com o `SUM`) | Consulta de gasto passando de ~10 ms no p95, ou equipes com dezenas de milhares de pedidos/mês. |
| **Fila + streaming + fallback entre provedores** | Timeout/erro do provedor afetando usuário (taxa de erro > 1%), ou pedido de streaming pela UI do Office. |
| **Trigger de imutabilidade + exportação da auditoria (SIEM)** | Primeiro cliente regulado (financeiro, saúde) ou primeira auditoria externa. |
| **Fuso e ciclo de faturamento por tenant** | Cliente fora de UTC-3 reclamando de "virada de mês" errada, ou faturamento por ciclo contratual. |
| **PII com NER + tokenização reversível** | Cliente pedindo resposta com o dado real de volta (ex.: redigir e-mail para o cliente citado), ou vazamento de nome/endereço visto na amostragem. |
| **Classificador de complexidade** (modelo pequeno ou regras aprendidas) no lugar da heurística | Nota dos evals estagnada por casos de fronteira, ou custo do modelo caro > ~60% do total sem ganho de qualidade medido. |
| **Schema/banco dedicado para cliente específico** | Exigência contratual de separação física. É exceção por cliente, não a regra. |
| **Observabilidade de verdade** (métricas e traces por tenant, alerta de custo) | Mais de 3 clientes: não dá mais para responder "quanto o cliente X gastou ontem e com qual latência" olhando o banco. |
| **Cache compartilhado** (Solid Cache ou Redis) para o limite de login, e `config.hosts` em produção | Mais de um processo ou servidor: o limite de 5 tentativas/min hoje vive na memória de cada processo e multiplica com eles. |
| **Limite de requisições por usuário** na API do Gateway | Primeiro abuso por volume (script em loop). Hoje o orçamento limita o **custo**, mas não a carga. |

## 7. Quando eu usaria Python ou Node em produção

O núcleo continua em Rails: governança, multi-tenancy e API são o ponto forte dele. Traria outra linguagem **atrás da interface do adapter**, como serviço lateral:

- **Python** para adapters de modelos reais com SDKs que só existem lá, tokenização exata, NER de PII e **evals em escala** (LLM-as-judge, datasets grandes). O Gateway chama por HTTP/gRPC; o contrato `complete(prompt:, task_type:)` não muda.
- **Node/TypeScript** para a UI do Office (web/add-in) e extensões de IDE do Dev, onde o ecossistema é esse.

O critério: só entra outra stack quando uma biblioteca ou um ecossistema essencial não existe em Ruby, e sempre atrás de uma interface que o Rails já define.

## 8. Onde cada decisão está registrada

| Tipo de decisão | Onde |
|---|---|
| Principais, com o que ganhei e o que troquei | Este documento, §4 |
| O que ficou simples de propósito (MVA) | Este documento, §5 |
| Quando reforçar e qual sinal indica a hora | Este documento, §6 |
| Combinadas antes do código (stack, RSpec, 402, moeda) | `docs/SDD.md` §13 |
| Regra de negócio detalhada (PII, roteador, orçamento, auditoria, administração) | `docs/SDD.md` §8, §9 e §14 |
| Toda mudança de regra depois de escrita, com data e motivo | `docs/SDD.md` §15 |
| Ordem das fases e o que muda essa ordem | `docs/ROADMAP.md` |
| O que a IA errou e como foi pego | `docs/USO-DE-IA.md` |
| Cada passo, isolado e revisável | `git log` (um commit por passo) |
