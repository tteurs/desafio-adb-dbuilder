#!/usr/bin/env bash
# Teste end-to-end contra o Gateway RODANDO (HTTP de verdade, sem nada em memória).
# Diferente de spec/fluxo (que chama o app Rails em memória), aqui passam rede, Puma, banco real e as CLIs
# como o usuário roda. Refaz o seed antes: apaga os dados de demonstração do banco de desenvolvimento.
#
# Uso: script/e2e.sh   (ORBITA_URL padrão http://localhost:3100; no container: http://localhost:3000)
set -uo pipefail
cd "$(dirname "$0")/.."
export ORBITA_URL="${ORBITA_URL:-http://localhost:3100}"
export LANG="${LANG:-C.UTF-8}"

pass=0; fail=0
ok()   { pass=$((pass + 1)); printf '  \033[32mok\033[0m   %s\n' "$1"; }
nok()  { fail=$((fail + 1)); printf '  \033[31mFAIL\033[0m %s\n       %s\n' "$1" "$2"; }
# check <descrição> <código esperado> <texto esperado na saída> <comando...>
check() {
  local desc="$1" want_code="$2" want_text="$3"; shift 3
  local out code
  out=$("$@" 2>&1); code=$?
  if [ "$code" != "$want_code" ]; then nok "$desc" "saída $code (esperado $want_code): ${out:0:200}"
  elif [ -n "$want_text" ] && ! grep -qF -- "$want_text" <<<"$out"; then nok "$desc" "faltou '$want_text' em: ${out:0:200}"
  else ok "$desc"; fi
}
http() { curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $1" "$ORBITA_URL$2"; }
not_contains() { ! grep -qF -- "$1" <<<"$2"; }

echo "e2e contra $ORBITA_URL"
for i in $(seq 1 30); do curl -sf -o /dev/null "$ORBITA_URL/up" && break; sleep 1; done
curl -sf -o /dev/null "$ORBITA_URL/up" || { echo "Gateway fora do ar em $ORBITA_URL"; exit 1; }
bin/rails db:seed:replant >/dev/null 2>&1 || { echo "falha ao refazer o seed"; exit 1; }

office() { ORBITA_TOKEN="$1" bin/orbita-office "${@:2}"; }
dev()    { ORBITA_TOKEN="$1" bin/orbita-dev "${@:2}"; }

echo "Office"
check "resume e-mail e lista ações" 0 "- [ ] Precisamos enviar o cronograma atualizado até sexta." office vertice-bruno-token resumir exemplos/email-cliente.txt
check "resumo vai para o modelo barato" 0 "modelo orbita-lite" office vertice-bruno-token resumir exemplos/email-cliente.txt
out=$(office vertice-bruno-token resumir exemplos/email-cliente.txt 2>&1)
if not_contains "carlos.souza@cliente.com.br" "$out" && not_contains "529.982.247-25" "$out" && grep -qF "2 dado(s) pessoal(is) mascarado(s)" <<<"$out"
then ok "CPF e e-mail mascarados na resposta"; else nok "CPF e e-mail mascarados na resposta" "${out:0:200}"; fi
check "orçamento da equipe" 0 "Equipe Jurídico" office vertice-bruno-token orcamento

echo "Dev"
check "revisão aponta SQL injection" 0 "SQL injection" dev vertice-carla-token revisar exemplos/pr-busca.diff
check "revisão vai para o modelo caro" 0 "modelo orbita-pro" dev vertice-carla-token revisar exemplos/pr-busca.diff
check "explica código citando o trecho" 0 '`module TokenCounter`' dev vertice-carla-token explicar app/services/token_counter.rb

echo "Orçamento por equipe (Acme, US\$ 0,02)"
check "1º pedido passa" 0 "modelo orbita-pro" dev acme-diego-token revisar exemplos/pr-busca.diff
check "2º pedido passa com aviso" 0 "aviso: Saldo restante" dev acme-diego-token revisar exemplos/pr-busca.diff
check "3º pedido bloqueado (saída 2)" 2 "passaria do limite" dev acme-diego-token revisar exemplos/pr-busca.diff
check "Vértice segue liberada" 0 "modelo orbita-lite" office vertice-bruno-token resumir exemplos/email-cliente.txt

echo "Auditoria e isolamento"
audit=$(curl -s "$ORBITA_URL/v1/audit_logs?per_page=100" -H "Authorization: Bearer acme-diego-token")
acme_req=$(ruby -rjson -e 'd = JSON.parse(STDIN.read)["data"]; puts d.find { _1["action"] == "request.completed" }["ai_request_id"]' <<<"$audit")
if ruby -rjson -e 'd = JSON.parse(STDIN.read)["data"]; a = d.map { _1["action"] }
  exit(d.all? { _1["actor_id"] && _1["occurred_at"] && _1["model"] && _1["cost_usd"] } && a.count("request.completed") == 2 && a.count("request.blocked") == 1 ? 0 : 1)' <<<"$audit"
then ok "auditoria da Acme: quem, quando, modelo, custo (2 atendidos, 1 bloqueado)"; else nok "auditoria da Acme" "${audit:0:200}"; fi
if not_contains "Resuma" "$audit" && not_contains "diff --git" "$audit"; then ok "auditoria sem conteúdo do pedido"; else nok "auditoria sem conteúdo do pedido" "${audit:0:200}"; fi
code=$(http vertice-ana-token "/v1/requests/$acme_req")
[ "$code" = "404" ] && ok "Vértice não lê pedido da Acme (404)" || nok "Vértice não lê pedido da Acme" "HTTP $code"
code=$(http acme-diego-token "/v1/requests/$acme_req")
[ "$code" = "200" ] && ok "Acme lê o próprio pedido (200)" || nok "Acme lê o próprio pedido" "HTTP $code"
tenants=$(curl -s "$ORBITA_URL/v1/audit_logs?per_page=100" -H "Authorization: Bearer vertice-ana-token" | ruby -rjson -e 'puts JSON.parse(STDIN.read)["data"].map { _1["tenant_id"] }.uniq.size')
[ "$tenants" = "1" ] && ok "auditoria da Vértice só tem a Vértice" || nok "auditoria da Vértice só tem a Vértice" "$tenants tenants"
code=$(http token-invalido "/v1/budget")
[ "$code" = "401" ] && ok "token inválido recusado (401)" || nok "token inválido recusado" "HTTP $code"

bin/rails db:seed:replant >/dev/null 2>&1
echo
echo "e2e: $pass ok, $fail falha(s) (dados de demonstração restaurados)"
[ "$fail" -eq 0 ]
