# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
#
# Órbita: o texto do pedido (`prompt`) chega aqui ANTES do mascaramento de PII. Sem o filtro, CPF e e-mail
# do cliente iam em claro para o log (achado na revisão de segurança, SDD §15). `response` e `reason` pelo
# mesmo motivo: conteúdo de cliente e texto livre de operador não vão para log.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  :prompt, :response, :reason
]
