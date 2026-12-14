# Roteiro da apresentação (20 min)

**Fio condutor:** *governança é o produto.* O Gateway é o lugar onde a empresa decide quem usa IA, quanto custa e que dado sai. Office e Dev são a prova de que isso funciona no dia a dia. E o processo (spec → testes → evals → rodar de verdade) é como eu lideraria o time.

A ordem segue a prioridade do enunciado: **Gateway → arquitetura → protótipos → roadmap**. A demo vem cedo, porque funcionando convence mais que slide.

## Antes da call (checklist)

- [ ] `bin/rails server -p 3100` rodando há pelo menos 1 minuto (primeiro request é mais lento).
- [ ] `DEMO_FAST=1 script/demo.sh` rodado uma vez para aquecer; depois `script/demo.sh` fica pronto para a call (ele refaz o seed sozinho).
- [ ] Para o passo 7: `make start` (porta 3100) e `make otp` à mão para o código MFA dos operadores de demo.
- [ ] Terminal com fonte grande (≥ 18 pt), tema claro, janela larga (a saída do `revisar` tem linhas longas).
- [ ] Abas abertas no editor/GitHub-preview: `docs/SDD.md` §7 (diagrama do fluxo), `docs/ARQUITETURA.md` §1 e §6, `docs/ROADMAP.md`, `git log --oneline`.
- [ ] **Plano B** se a demo falhar: `docs/PROTOTIPOS.md` tem as saídas reais de todos os comandos.

## Roteiro

### 0:00–1:30 · Abertura

- Uma frase de contexto meu, com escala (sistemas enterprise que já mantive: Decisiv/PACCAR, TuneCore), para ancorar por que o desenho prioriza isolamento e auditoria.
- Como li o desafio: *"a Órbita vai virar produto vendido para outras empresas; então a parte que não pode errar é a fronteira entre clientes e o controle de custo e de dado. Comecei por ela."*
- Agenda: demo → por dentro do Gateway → o que os testes não pegaram → arquitetura e roadmap → como eu lideraria.

### 1:30–7:30 · Demo ao vivo (`script/demo.sh`)

| Passo | O que mostrar | Frase-chave |
|---|---|---|
| 1. Office resume e-mail | E-mail com e-mail e CPF do cliente → resumo com `[EMAIL_1]`, `[CPF_1]` e checklist de ações | "O dado pessoal não chegou ao modelo nem ao banco, e o usuário **vê** isso no rodapé." |
| 2. Dev revisa diff | 3 achados (debug, credencial, SQL injection), modelo `orbita-pro` | "Revisão de código vale o modelo caro; o roteador decidiu isso, não o usuário." |
| 3. Orçamento da Acme | 1º ok, 2º com aviso, 3º bloqueado com o motivo, saída 2 | "O bloqueio usa o pior caso do próximo pedido: nunca passa do limite. E avisa antes, porque o primeiro desenho não avisava (já explico)." |
| 4. Auditoria | Eventos com ator, ação, modelo, custo, sem conteúdo | "A trilha não tem prompt nem resposta: pode ter retenção longa e acesso amplo sem expor dado." |
| 5. Isolamento | Admin da Vértice lê pedido da Acme → **404** | "404 e não 403: nem confirma que o recurso existe. O tenant vem do token, nunca do corpo." |
| 6. Evals | 14/14 = 100%, mínimo 100% | "Chegar aos 100% sem trapacear teve uma história. Volto nela." |
| 7. Backoffice (v1.1, ~1 min, se o tempo deixar) | `/backoffice/index.html`: login com chave + MFA (`make otp`), evals de `orbita-pro-2` → ativar → conceder à Vértice; painel do cliente mostra o modelo no plano | "Modelo novo só entra se passar nos evals; o cliente só restringe, nunca amplia o plano. E o acesso do suporte é só leitura e aparece na auditoria do próprio cliente." |

### 7:30–10:30 · O Gateway por dentro

Mostrar o diagrama do **SDD §7** e passar pelo fluxo: token → tenant → máscara → roteador → lock da equipe → modelo → auditoria.

Três decisões para defender (uma frase cada, detalhe só se perguntarem):
1. **Banco compartilhado com `tenant_id`**, tenant derivado do token e escopo sempre a partir de `Current.tenant`. Row-Level Security fica como próximo reforço.
2. **Lock na linha da equipe** para o orçamento não estourar com pedidos simultâneos. *"O teste de concorrência prova: tirando o lock, ele falha 3 de 3."*
3. **Roteador por heurística explicável**, com o motivo gravado na auditoria (`routing_reason`). Previsível e auditável, mas com limites, e os evals mostram quais.

### 10:30–13:00 · O que os testes não pegaram (a parte mais importante)

Mostrar `git log --oneline` e contar a sequência:
- **Evals começaram em 66,7%** com todos os testes verdes. Três problemas reais: revisão de diff indo para o modelo barato, regex de SQL injection furada, resumo sem ações. Cada correção virou commit, e a nota subiu: 75 → 83 → 92%.
- **Rodar as CLIs contra o servidor** pegou mais três: acentos quebrando no terminal, **bloqueio sem aviso a 69% de uso** (falha de desenho na minha própria spec) e explicação citando comentário.
- **A última falha, e por que eu não aceitei o atalho:** pergunta pedindo comparação ia para o modelo barato. O atalho (subir o peso das palavras-chave para tudo) mandaria para o caro qualquer resumo que mencionasse "análise". A correção foi pesar pela origem do texto: pergunta é pedido do usuário; resumo é conteúdo de terceiros. Escrevi primeiro o caso de eval que **pega o atalho**, depois a correção. No caminho, o eval revelou um bug antigo: "por que" casava com "por **que**stões".

Mensagem: *"Teste verde prova a regra; eval prova o resultado para o usuário; e rodar como o usuário roda pega o resto. Eu não confio num só."*

### 13:00–16:30 · Arquitetura e roadmap

- **ARQUITETURA §1:** a regra de ouro: nenhuma frente fala direto com o provedor de modelo. Identidade, clientes, gateway, observabilidade e evals são compartilhados; conectores, modelos de tarefa e agentes são de cada frente.
- **MVA:** token estático, `SUM` na hora, regex para PII, chamada síncrona. *"Tudo atrás de uma interface pequena; trocar a implementação não muda a API."*
- **1→20 clientes (§6):** escolher 2–3 linhas da tabela e falar do **sinal**, não só do reforço. Ex.: *"RLS não espera incidente: entra no primeiro contrato externo." "Reserva de custo entra quando a espera do lock aparecer no p95, ou no primeiro modelo real."*
- **Roadmap:** 4 fases, um objetivo por fase: valor interno → Dev e qualidade online → pronto para vender → pilotos e agentes. Fechar com **o que muda a ordem**: *"se um cliente grande quiser assinar no mês 4, a Fase 3 vem antes do Dev; venda paga o time."*

### 16:30–18:30 · Como eu lideraria o time

Tudo aqui já foi feito neste repositório, então é prática e não promessa:
- **Spec antes do código**, com registro de mudanças: a spec é viva e diz por que mudou.
- **Passos pequenos, cada um testado e commitado:** histórico que se revisa e se reverte.
- **Prova inversa** em regra crítica: quebrar o código e ver o teste falhar.
- **Evals como gate de qualidade** na suíte, não um relatório que ninguém lê.
- **IA declarada e verificada:** `docs/USO-DE-IA.md` lista o que a IA errou e como foi pego. *"IA acelera o time; o papel do tech lead é garantir que a verificação acompanha a velocidade."*

### 18:30–20:00 · Fechamento

- O que ficou de fora e por quê (README, última seção): modelos reais, SSO, RLS, faturamento. Painel do cliente, backoffice e Docker entraram depois (v1.1 e `make`).
- Uma frase final: *"Eu priorizei o que não pode errar num produto multi-tenant: isolamento, custo e dado, e deixei simples todo o resto, com o sinal de quando reforçar."*
- Abrir para perguntas.

## Se o tempo for 10 minutos

Fazer só: abertura (1 min) → demo passos 1, 3 e 5 (4 min) → "o que os testes não pegaram" (3 min) → arquitetura §6 + roadmap em uma frase (2 min). O resto vira resposta a perguntas.

## Números para ter na ponta da língua

| | |
|---|---|
| Testes | 205 specs (v1.1) (unitários + regra de negócio + CLIs ponta a ponta + teste de fluxo do enunciado) |
| Evals | 14 casos, 14 passando (100%), mínimo 100%, gate na suíte |
| Evolução dos evals | 66,7 → 75,0 → 83,3 → 91,7 → 92,3 → 100% |
| Commits | ~25, um por passo |
| Custo por pedido (simulado) | resumo ≈ US$ 0,0001 (lite) · revisão ≈ US$ 0,0035 (pro), ~30× mais cara |
| Pior caso reservado no bloqueio | 500 tokens de saída do modelo escolhido |
