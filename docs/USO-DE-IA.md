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
