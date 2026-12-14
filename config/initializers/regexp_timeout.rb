# Defesa contra ReDoS: o roteador, o mascaramento de PII e os modelos simulados aplicam regex em texto do
# cliente (até 20 mil caracteres). Nenhuma deveria passar de milissegundos; se alguma travar, falha em 1 s
# (Regexp::TimeoutError vira 500) em vez de prender o processo.
Regexp.timeout = 1.0
