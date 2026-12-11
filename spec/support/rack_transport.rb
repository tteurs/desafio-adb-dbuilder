require Rails.root.join("clients/orbita/client")

# Transporte dos clientes CLI que chama o app Rails em memória: teste ponta a ponta sem subir servidor.
RackTransport = lambda do |method, url, headers, body|
  env = headers.transform_keys { |k| k == "Content-Type" ? "CONTENT_TYPE" : "HTTP_#{k.upcase.tr('-', '_')}" }
  env[:method] = method.to_s.upcase
  env[:input] = body.to_s
  res = Rack::MockRequest.new(Rails.application).request(env.delete(:method), URI(url).request_uri, env)
  [ res.status, res.body ]
end
