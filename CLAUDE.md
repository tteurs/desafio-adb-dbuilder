Leia DESAFIO.md nesta pasta — é o desafio técnico da vaga de Tech Lead na ADB. Stack já definida: Rails API-only + Postgres. Comece pelo Bloco 0: redija docs/SDD.md e me mostre o esqueleto da spec ANTES de gerar o scaffold do Rails. Mantenha docs/USO-DE-IA.md atualizado desde o início (é entregável). Prioridade: Gateway funcional primeiro; meta fechar ~13/12 pra sobrar buffer de teste.

## Regra de trabalho: cada passo commitado e testado
- **Toda etapa vira commit próprio, passo a passo**, mesmo sem repositório remoto (commit local já basta; não fazer push sem pedido). Um commit por passo coerente (ex.: migration+models, um serviço, um endpoint), nunca um bloco inteiro num commit só.
- **Teste junto com o passo, com RSpec, o mais cedo possível:** o passo só é commitado com seus specs escritos e `bundle exec rspec` verde.
  - **Testes unitários** para cada serviço/model (`spec/services`, `spec/models`).
  - **Testes do modelo de negócio** (regras do SDD: isolamento entre tenants, roteamento, orçamento com aviso/bloqueio, auditoria, PII) em request specs (`spec/requests`).
- Teste que protege uma regra crítica precisa da **prova inversa**: quebrar o código de propósito e ver o teste falhar.
