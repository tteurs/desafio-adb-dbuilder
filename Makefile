# Órbita: ambiente de desenvolvimento em Docker.
# Uso: make <alvo>   (make help lista tudo)

COMPOSE ?= docker compose
APP     := $(COMPOSE) exec app
PORT    ?= 3100
URL     := http://localhost:$(PORT)

.DEFAULT_GOAL := help
.PHONY: help start stop restart recreate status logs build shell console seed test e2e test-all evals lint demo cli-office cli-dev otp

help: ## Lista os alvos
	@grep -E '^[a-z0-9-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  \033[36mmake %-11s\033[0m %s\n", $$1, $$2}'

start: ## Sobe Postgres + Gateway (build se preciso) e espera ficar saudável
	ORBITA_PORT=$(PORT) $(COMPOSE) up -d --build --wait
	@echo "Gateway em $(URL)  ·  tokens de demo: vertice-ana-token, vertice-bruno-token, vertice-carla-token, acme-diego-token"

stop: ## Para os containers (mantém banco e gems)
	$(COMPOSE) stop

restart: stop start ## Para e sobe de novo, sem apagar dados

recreate: ## Apaga TUDO (containers, banco, gems), reconstrói e sobe do zero com o seed
	$(COMPOSE) down --volumes --remove-orphans
	ORBITA_PORT=$(PORT) $(COMPOSE) build --no-cache app
	ORBITA_PORT=$(PORT) $(COMPOSE) up -d --wait
	@echo "Ambiente recriado do zero em $(URL)"

status: ## Estado dos containers
	$(COMPOSE) ps

logs: ## Acompanha os logs do Gateway
	$(COMPOSE) logs -f app

build: ## Reconstrói a imagem do Gateway
	$(COMPOSE) build app

shell: ## Terminal dentro do container do Gateway
	$(APP) bash

console: ## Console Rails
	$(APP) bin/rails console

seed: ## Volta os dados de demonstração ao estado inicial
	$(APP) bin/rails db:seed:replant

test: ## Suíte RSpec completa: unitários, regras de negócio, fluxo e gate de evals (banco de teste)
	$(COMPOSE) exec -e RAILS_ENV=test app bash -c "bin/rails db:prepare >/dev/null && bundle exec rspec"

e2e: ## End-to-end: fluxo do desafio (spec/fluxo) + CLIs e API contra o servidor rodando (refaz o seed)
	$(COMPOSE) exec -e RAILS_ENV=test app bash -c "bin/rails db:prepare >/dev/null && bundle exec rspec spec/fluxo"
	$(COMPOSE) exec app script/e2e.sh

test-all: test e2e evals lint ## Tudo: suíte completa + e2e + nota dos evals + rubocop/brakeman
	@echo "test-all: tudo verde"

evals: ## Roda os evals e mostra a nota (mínimo 100%)
	$(APP) bin/rails evals:run

lint: ## Rubocop + Brakeman
	$(APP) bash -c "bin/rubocop && bin/brakeman -q --no-pager"

demo: ## Demo da apresentação (DEMO_FAST=1 para rodar sem pausas)
	$(COMPOSE) exec -e DEMO_FAST=$(DEMO_FAST) app script/demo.sh

cli-office: ## Office: make cli-office ARGS="resumir exemplos/email-cliente.txt" TOKEN=vertice-bruno-token
	$(COMPOSE) exec -e ORBITA_TOKEN=$(or $(TOKEN),vertice-bruno-token) app bin/orbita-office $(ARGS)

cli-dev: ## Dev: make cli-dev ARGS="revisar exemplos/pr-busca.diff" TOKEN=vertice-carla-token
	$(COMPOSE) exec -e ORBITA_TOKEN=$(or $(TOKEN),vertice-carla-token) app bin/orbita-dev $(ARGS)

otp: ## Código MFA atual dos operadores de demo do backoffice (segredo fixo do seed, só para demo)
	@$(APP) bin/rails platform:otp SECRET=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP 2>/dev/null | tail -1
