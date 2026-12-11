# Desafio técnico — Tech Lead (ADB / Randon Corp)
## A plataforma Órbita: Gateway, Dev e Office

> Aviso. Este desafio é fictício e serve apenas para avaliação. Nenhum material entregue será reaproveitado pela DB.

## Contexto
A **Vértice** é uma empresa de serviços digitais com 1.200 pessoas. Para ganhar produtividade, está construindo a **Órbita**, uma plataforma de IA própria, com três frentes:
- **Órbita Office:** assistente para o dia a dia de áreas não técnicas.
- **Órbita Dev:** assistente para quem desenvolve, integrado ao fluxo de código, com agentes.
- **Órbita Gateway:** camada única de acesso aos modelos de IA, com governança (quem usa o quê, quanto custa, que dados saem) e orquestração entre modelos.

A Órbita roda hoje dentro da Vértice e a meta é virar produto vendido a outras empresas em 12 meses. O time técnico é pequeno e você seria a liderança técnica dele.

## O desafio tem três partes

### Parte 1: Núcleo do Gateway (funcional)
Construir uma fatia funcional do Gateway. O serviço deve:
- Receber pedidos de usuários de **dois clientes (tenants)**, com dados **isolados** entre eles.
- **Rotear** cada pedido para um entre dois modelos, por uma regra simples, como **custo contra complexidade**. Os modelos podem ser **simulados**.
- Aplicar **orçamento mensal por equipe**, com **aviso e bloqueio**.
- Registrar uma **trilha de auditoria**: quem pediu, quando, qual modelo e qual custo.
- **Desejável:** mascarar dados pessoais (CPF e e-mail) antes de enviar o pedido ao modelo.

### Parte 2: Protótipos do Office e do Dev
Escolha um fluxo para cada frente, o que você considerar com mais valor para o usuário, e prototipe os dois sobre o Gateway que você construiu. Para cada um, entregue:
- O fluxo do usuário, de ponta a ponta, em **diagrama ou storyboard**.
- Um **protótipo mínimo que funcione**, de interface simples ou linha de comando. Não precisa ser bonito, precisa mostrar que o fluxo se sustenta.
- Uma **nota de uma linha** dizendo por que escolheu esse fluxo e não outro.

### Parte 3: Arquitetura e roadmap
- Um **desenho da arquitetura** da Órbita completa, mostrando o que as três frentes compartilham (identidade, clientes, gateway, observabilidade, avaliação de qualidade) e o que é específico de cada uma.
- As **decisões principais** e o que você trocou por elas.
- O que deixou **simples de propósito (MVA)**, o que reforçaria se a plataforma passasse de **1 para 20 clientes** e qual **sinal** indicaria que a hora chegou.
- Um **roadmap de 12 meses** em fases, com o que entra em cada uma, o que fica de fora e o que faria mudar a ordem.

## O que entregar
- **Especificação escrita antes do código (SDD).**
- Códigos, com **testes automatizados** e um conjunto pequeno de casos que avalie a qualidade das respostas (**evals**).
- Fluxos e protótipos do Office e do Dev.
- Documento de arquitetura, com desenho e decisões.
- Roadmap.
- Um **registro de como você usou IA** no trabalho, incluindo o que precisou corrigir.
- Instruções para rodar o projeto.

## Regras
- Prazo de 1 semana *(5 dias corridos a partir de 10/12 → entregar até ~14/12).*
- Apresentação em 20 minutos via call.
- Linguagem e ferramentas livres.
- O uso de IA é esperado e deve ser declarado.
- **Entrega parcial é aceita**, desde que você documente o que ficou de fora e por quê.
- **Se o tempo apertar, priorize nesta ordem: Gateway, arquitetura, protótipos, roadmap.**

---
*Fonte: enunciado recebido por e-mail em 10/12/2026.*
