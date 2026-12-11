# Protótipos: Órbita Office e Órbita Dev

Duas CLIs em Ruby, só com a biblioteca padrão, que falam com o Gateway pela API HTTP com o token do usuário. Elas **não têm regra de negócio**: máscara de PII, roteamento, orçamento e auditoria acontecem no Gateway. A CLI só monta o pedido e mostra o resultado **com o rodapé de governança** (modelo, custo, PII mascarada, orçamento).

| Frente | Fluxo | Por que esse e não outro (uma linha) |
|---|---|---|
| **Office** | `orbita-office resumir <arquivo>`: resume e-mail/documento e lista ações e prazos | É a tarefa mais frequente de quem não é técnico e onde mais aparece dado pessoal de cliente, então prova valor e governança no mesmo fluxo. |
| **Dev** | `git diff main \| orbita-dev revisar`: revisão do diff antes de abrir o PR | Pega o problema quando corrigir ainda é barato, e é o fluxo que justifica o modelo caro, o que coloca o roteador e o orçamento à prova. |

## Como rodar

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

Os tokens vêm do seed (`bin/rails db:seed`). Códigos de saída: `0` ok · `1` uso/configuração · `2` bloqueado por orçamento · `3` erro do Gateway ou de conexão. O `2` permite usar `orbita-dev revisar` num hook de git sem travar o desenvolvedor quando o orçamento acaba.

## Órbita Office: resumir com ações e prazos

```mermaid
flowchart LR
  A[Pessoa recebe e-mail longo<br/>com dados de cliente] --> B["orbita-office resumir email.txt"]
  B --> C{Gateway}
  C --> D[Mascara CPF e e-mail]
  D --> E[Roteador: resumo é simples<br/>→ orbita-lite, barato]
  E --> F{Orçamento da equipe}
  F -- ok --> G[Modelo resume e<br/>extrai ações e prazos]
  F -- estouraria --> X[402: bloqueado<br/>com o motivo]
  G --> H[Auditoria: quem, quando,<br/>modelo, custo, sem conteúdo]
  H --> I[Resumo + checklist de ações<br/>+ rodapé de governança]
  I --> J[Pessoa copia as ações<br/>para a agenda / tarefa]
```

Saída real (servidor local, seed):

```text
$ ORBITA_TOKEN=vertice-bruno-token bin/orbita-office resumir exemplos/email-cliente.txt
Resumo: Oi, pessoal. O cliente Carlos Souza ([EMAIL_1], CPF [CPF_1]) aprovou o escopo da fase 2.

Ações:
- [ ] Precisamos enviar o cronograma atualizado até sexta.
- [ ] A Paula deve confirmar a equipe alocada até quarta.

-- modelo orbita-lite · custo US$ 0.000121 · 2 dado(s) pessoal(is) mascarado(s) antes do envio · orçamento 0.0% usado (US$ 0.000190 de 10.000000, ok)
```

O e-mail e o CPF do cliente nunca chegaram ao modelo nem ao banco, e o usuário **vê** que isso aconteceu.

## Órbita Dev: revisar o diff antes do PR

```mermaid
flowchart LR
  A[Dev termina a mudança] --> B["git diff main | orbita-dev revisar"]
  B --> C{Gateway}
  C --> D[Mascara PII do diff]
  D --> E[Roteador: revisão de código<br/>→ orbita-pro]
  E --> F{Orçamento da equipe}
  F -- em aviso e diff simples --> L[orbita-lite<br/>economiza]
  F -- estouraria --> X[402 · saída 2<br/>motivo + saldo restante]
  F -- ok --> G[Modelo lista achados<br/>e dá o veredito]
  L --> G
  G --> H[Auditoria]
  H --> I{Veredito}
  I -- achados --> J[Dev corrige e roda de novo]
  J --> B
  I -- pode abrir --> K[Abre o PR]
```

Saída real:

```text
$ ORBITA_TOKEN=vertice-carla-token bin/orbita-dev revisar < exemplos/pr-busca.diff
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

Governança em ação, com a equipe Financeiro da Acme (orçamento de demo de US$ 0,02):

```text
$ ORBITA_TOKEN=acme-diego-token bin/orbita-dev revisar < exemplos/pr-busca.diff   # 1º
-- modelo orbita-pro · custo US$ 0.003470 · orçamento 17.4% usado (US$ 0.003470 de 0.020000, ok)
$ ORBITA_TOKEN=acme-diego-token bin/orbita-dev revisar < exemplos/pr-busca.diff   # 2º
aviso: Saldo restante (US$ 0.013060) não cobre outro pedido como este.
-- modelo orbita-pro · custo US$ 0.003470 · orçamento 34.7% usado (US$ 0.006940 de 0.020000, ok)
$ ORBITA_TOKEN=acme-diego-token bin/orbita-dev revisar < exemplos/pr-busca.diff   # 3º
bloqueado: Este pedido pode custar até US$ 0.016070 e passaria do limite da equipe Financeiro (restam US$ 0.013060).
```

Também existe `orbita-dev explicar <arquivo>` (explicação de código) e `orcamento` nas duas CLIs.

## O que o teste ponta a ponta mostrou (e virou correção)

Rodar as CLIs contra o servidor de verdade pegou três problemas que os specs não pegavam. Cada um virou commit com spec de regressão:

1. **Acentos quebravam a CLI** quando o terminal estava em US-ASCII. Os specs usavam `StringIO` já em UTF-8.
2. **Bloqueio sem aviso:** com orçamento pequeno, a equipe era bloqueada com 69% de uso e a mensagem dizia "esgotado". O bloqueio usa o pior caso do próximo pedido; o aviso só olhava o gasto. Agora o 402 explica o motivo, e a resposta avisa quando o saldo não cobre outro pedido igual.
3. **`explicar` citava o comentário** em vez do código. Virou caso de eval.

## Testes

- `spec/clients/*`: as CLIs rodam **contra o app Rails em memória** (transporte Rack), então cada spec é ponta a ponta de verdade, sem servidor: CLI → HTTP → Gateway → banco.
- Cobrem: resumo do stdin e de arquivo, PII que não aparece na saída, aviso e bloqueio de orçamento, códigos de saída, erros de uso, token inválido, diff gigante recusado pelo Gateway.

## Limites assumidos (protótipo)

- Sem integração com cliente de e-mail, IDE ou GitHub: a CLI prova o fluxo; a integração é trabalho de produto (ver ROADMAP).
- `revisar` não decide o código de saída pelo veredito (achados ≠ falha). Para virar gate de pre-push, a API devolveria o veredito estruturado, não só texto.
- **Agentes no Dev:** o enunciado descreve o Dev "com agentes", mas escolhi revisão de diff (sem agente) como primeiro fluxo. Um agente que age sozinho precisa antes de limite de passos e de custo por tarefa no Gateway; sem isso, o orçamento por equipe vira a única trava. Agentes entram na Fase 4 do roadmap.
- Respostas vêm de modelos simulados (SDD §8.3): mostram o **fluxo e a governança**, não a inteligência de um LLM real.
