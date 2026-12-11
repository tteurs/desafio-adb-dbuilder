require_relative "client"

module Orbita
  # Base das CLIs: I/O injetável (testável), rodapé de governança e códigos de saída.
  # Saída: 0 ok · 1 uso/config · 2 bloqueado por orçamento · 3 erro do Gateway/conexão
  class Cli
    EXIT_OK = 0
    EXIT_USAGE = 1
    EXIT_BUDGET = 2
    EXIT_ERROR = 3

    def initialize(argv, stdin: $stdin, stdout: $stdout, stderr: $stderr, env: ENV, transport: Client::NetHttpTransport)
      @argv = argv.dup
      @stdin, @stdout, @stderr, @env, @transport = stdin, stdout, stderr, env, transport
    end

    def run
      command = @argv.shift
      return usage(EXIT_OK) if [ nil, "-h", "--help", "ajuda" ].include?(command)
      return usage(EXIT_USAGE, "comando desconhecido: #{command}") unless commands.include?(command)

      send("cmd_#{command}")
    rescue Client::ConfigError, Client::ConnectionError, InputError => e
      @stderr.puts "erro: #{e.message}"
      e.is_a?(Client::ConnectionError) ? EXIT_ERROR : EXIT_USAGE
    end

    class InputError < StandardError; end

    private

    def client = @client ||= Client.from_env(@env, transport: @transport)

    # Lê de um arquivo ou, com "-" / sem argumento e entrada canalizada, do stdin.
    def read_input(path)
      text = if path.nil? || path == "-"
        raise InputError, "nada na entrada; passe um arquivo ou use um pipe" if @stdin.tty?
        @stdin.read
      else
        raise InputError, "arquivo não encontrado: #{path}" unless File.file?(path)
        File.binread(path)
      end
      # Lê como UTF-8 independente do LANG do terminal (achado no teste ponta a ponta).
      text = text.to_s.dup.force_encoding(Encoding::UTF_8)
      raise InputError, "a entrada precisa estar em UTF-8" unless text.valid_encoding?
      raise InputError, "entrada vazia" if text.to_s.strip.empty?
      text
    end

    def ask(prompt:, task_type:, client_name:)
      res = client.create_request(prompt:, task_type:, client: client_name)
      if res.ok?
        @stdout.puts res.body["response"]
        @stdout.puts
        @stdout.puts footer(res.body)
        Array(res.body["warnings"]).each { |w| @stderr.puts "aviso: #{w}" }
        EXIT_OK
      elsif res.error_code == "budget_exceeded"
        @stderr.puts "bloqueado: #{res.error_message}"
        # Sem a palavra de status: "ok" logo depois de "bloqueado" confundia (achado revisando a demo).
        b = res.body.dig("error", "budget")
        @stderr.puts "orçamento: #{b['used_pct']}% usado (US$ #{b['spent_usd']} de #{b['limit_usd']})" if b
        EXIT_BUDGET
      else
        @stderr.puts "erro (#{res.status} #{res.error_code}): #{res.error_message}"
        EXIT_ERROR
      end
    end

    def cmd_orcamento
      res = client.budget
      return api_error(res) unless res.ok?
      @stdout.puts "Equipe #{res.body['team']} (#{res.body['month']}): #{budget_line(res.body)}"
      EXIT_OK
    end

    def api_error(res)
      @stderr.puts "erro (#{res.status} #{res.error_code}): #{res.error_message}"
      EXIT_ERROR
    end

    def footer(body)
      usage = body["usage"] || {}
      parts = [ "modelo #{body['model']}", "custo US$ #{usage['cost_usd']}" ]
      masked = body.dig("pii", "masked_count").to_i
      parts << "#{masked} dado(s) pessoal(is) mascarado(s) antes do envio" if masked.positive?
      parts << budget_line(body["budget"]) if body["budget"]
      "-- " + parts.join(" · ")
    end

    def budget_line(b)
      "orçamento #{b['used_pct']}% usado (US$ #{b['spent_usd']} de #{b['limit_usd']}, #{b['status']})"
    end

    def usage(code, error = nil)
      (code.zero? ? @stdout : @stderr).tap do |io|
        io.puts "erro: #{error}" if error
        io.puts help_text
      end
      code
    end
  end
end
