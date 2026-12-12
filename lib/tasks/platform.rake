namespace :platform do
  desc "Cria operador do backoffice: NAME=... EMAIL=... ROLE=support|ops (mostra chave e segredo MFA uma vez)"
  task operator: :environment do
    operator, key, secret = Operator.provision!(name: ENV.fetch("NAME"), email: ENV.fetch("EMAIL"), role: ENV.fetch("ROLE", "support"))
    puts "Operador #{operator.email} (#{operator.role}) criado. Guarde agora, não aparece de novo:"
    puts "  chave de API:   #{key}"
    puts "  segredo MFA:    #{secret}"
    puts "  app autenticador: #{Totp.provisioning_uri(secret, operator.email)}"
  end

  desc "Código MFA atual a partir de um segredo: SECRET=... (para demo/dev; exige conhecer o segredo)"
  task otp: :environment do
    puts Totp.code(ENV.fetch("SECRET"))
  end
end
