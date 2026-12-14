require "json"
require "net/http"
require "uri"

module Orbita
  # Cliente mínimo da API do Gateway, só com a stdlib (os protótipos não dependem do Rails).
  # O transporte é injetável: em produção usa Net::HTTP; nos testes, o app Rails direto (Rack).
  class Client
    Response = Struct.new(:status, :body, keyword_init: true) do
      def ok? = status.between?(200, 299)
      def error_code = body.dig("error", "code")
      def error_message = body.dig("error", "message")
    end

    class ConfigError < StandardError; end
    class ConnectionError < StandardError; end

    NetHttpTransport = lambda do |method, url, headers, body|
      uri = URI(url)
      req = (method == :post ? Net::HTTP::Post : Net::HTTP::Get).new(uri, headers)
      req.body = body if body
      res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 5, read_timeout: 60) do |http|
        http.request(req)
      end
      [ res.code.to_i, res.body.to_s ]
    rescue SystemCallError, Net::OpenTimeout, Net::ReadTimeout, SocketError => e
      raise ConnectionError, "não consegui falar com o Gateway em #{url} (#{e.class}). Ele está rodando?"
    end

    LOCAL_HOSTS = %w[localhost 127.0.0.1 ::1 [::1]].freeze
    # Caracteres de controle (ESC, BEL, CR...) menos quebra de linha e tab. A resposta do modelo pode repetir
    # texto que veio de fora (um diff, um e-mail); escrita crua no terminal, uma sequência ANSI reescreve a tela.
    CONTROL_CHARS = /[\u0000-\u0008\u000B-\u001F\u007F\u0080-\u009F]/

    def self.from_env(env = ENV, transport: NetHttpTransport)
      token = env["ORBITA_TOKEN"].to_s
      raise ConfigError, "defina ORBITA_TOKEN (ex.: export ORBITA_TOKEN=vertice-ana-token)" if token.empty?
      base_url = env.fetch("ORBITA_URL", "http://localhost:3000")
      check_transport_security!(base_url)
      new(base_url:, token:, transport:)
    end

    # O token vai no header: fora da máquina local, só por HTTPS.
    def self.check_transport_security!(base_url)
      uri = URI(base_url)
      return if uri.scheme == "https"
      return if uri.scheme == "http" && local_host?(uri.host)

      raise ConfigError, "ORBITA_URL precisa ser https:// fora da máquina local (o token iria em texto puro): #{base_url}"
    rescue URI::InvalidURIError
      raise ConfigError, "ORBITA_URL inválida: #{base_url}"
    end

    # .localhost e .test são reservados (RFC 2606/6761): nunca resolvem fora da máquina ou do ambiente de teste.
    def self.local_host?(host)
      LOCAL_HOSTS.include?(host) || host.to_s.end_with?(".localhost", ".test")
    end

    def self.sanitize(value)
      case value
      when String then value.gsub(CONTROL_CHARS, "")
      when Array then value.map { |v| sanitize(v) }
      when Hash then value.transform_values { |v| sanitize(v) }
      else value
      end
    end

    def initialize(base_url:, token:, transport: NetHttpTransport)
      @base_url = base_url.chomp("/")
      @token = token
      @transport = transport
    end

    def create_request(prompt:, task_type:, client:)
      call(:post, "/v1/requests", { prompt:, task_type:, client: })
    end

    def budget = call(:get, "/v1/budget")

    private

    def call(method, path, payload = nil)
      headers = { "Authorization" => "Bearer #{@token}", "Accept" => "application/json" }
      headers["Content-Type"] = "application/json" if payload
      status, raw = @transport.call(method, "#{@base_url}#{path}", headers, payload && JSON.generate(payload))
      Response.new(status:, body: parse(raw))
    end

    def parse(raw)
      self.class.sanitize(JSON.parse(raw))
    rescue JSON::ParserError
      { "error" => { "code" => "bad_response", "message" => "resposta inválida do Gateway" } }
    end
  end
end
