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
