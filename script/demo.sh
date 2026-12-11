#!/usr/bin/env bash
# Demo ao vivo da apresentação (docs/APRESENTACAO.md). Precisa do Gateway rodando:
#   bin/rails server -p 3100
# Uso: script/demo.sh          (pausa entre os passos; Enter para seguir)
#      DEMO_FAST=1 script/demo.sh   (sem pausas)
set -uo pipefail
cd "$(dirname "$0")/.."
export ORBITA_URL="${ORBITA_URL:-http://localhost:3100}"
export LANG="${LANG:-en_US.UTF-8}"

step() { printf '\n\033[1;36m== %s\033[0m\n' "$1"; [ -n "${DEMO_FAST:-}" ] || read -r -p "(Enter)" _; }
run()  { printf '\033[2m$ %s\033[0m\n' "$*"; eval "$@"; printf '\033[2m[saída %s]\033[0m\n' "$?"; }
json() { ruby -Eutf-8 -rjson -e "$1"; }

curl -sf -o /dev/null "$ORBITA_URL/up" || { echo "Gateway fora do ar em $ORBITA_URL. Rode: bin/rails server -p 3100"; exit 1; }

step "0. Estado limpo (seed: 2 tenants, 4 usuários)"
bin/rails db:seed:replant 2>/dev/null | grep -v '^$'

step "1. Office: resumir e-mail com dados de cliente (PII mascarada, modelo barato)"
run cat exemplos/email-cliente.txt
run ORBITA_TOKEN=vertice-bruno-token bin/orbita-office resumir exemplos/email-cliente.txt

step "2. Dev: revisar diff antes do PR (roteador escolhe o modelo caro)"
run ORBITA_TOKEN=vertice-carla-token bin/orbita-dev revisar '<' exemplos/pr-busca.diff

step "3. Orçamento: equipe da Acme (US\$ 0,02) — aviso e bloqueio"
for i in 1 2 3; do
  printf '\033[2m# pedido %s\033[0m\n' "$i"
  run "ORBITA_TOKEN=acme-diego-token bin/orbita-dev revisar < exemplos/pr-busca.diff 2>&1 | grep -E '^--|^aviso|^bloqueado'"
done

step "4. Auditoria da Acme (admin): quem, quando, modelo, custo — sem conteúdo"
curl -s "$ORBITA_URL/v1/audit_logs?per_page=5" -H "Authorization: Bearer acme-diego-token" |
  json 'JSON.parse(STDIN.read)["data"].each { |l| puts [l["occurred_at"], "ator=#{l["actor_id"]}", l["action"].ljust(17), l["model"].to_s.ljust(11), "US$ #{l["cost_usd"]}"].join("  ") }'

step "5. Isolamento: admin da Vértice tenta ler pedido da Acme"
id=$(curl -s "$ORBITA_URL/v1/audit_logs?per_page=1" -H "Authorization: Bearer acme-diego-token" | json 'puts JSON.parse(STDIN.read)["data"][0]["ai_request_id"]')
run "curl -s -o /dev/null -w 'GET /v1/requests/$id com token da Vértice → HTTP %{http_code}\n' -H 'Authorization: Bearer vertice-ana-token' $ORBITA_URL/v1/requests/$id"
curl -s "$ORBITA_URL/v1/audit_logs?per_page=100" -H "Authorization: Bearer vertice-ana-token" |
  json 'd = JSON.parse(STDIN.read)["data"]; puts "Auditoria vista pela Vértice: #{d.size} eventos, tenant_ids #{d.map { _1["tenant_id"] }.uniq}"'

step "6. Qualidade: evals"
run "bin/rails evals:run 2>/dev/null"
