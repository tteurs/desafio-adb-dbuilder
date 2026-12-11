module CliHelpers
  # Roda uma CLI em memória contra o app Rails. Devolve [código, stdout, stderr].
  def run_cli(klass, argv, token:, stdin: "")
    input = StringIO.new(stdin)
    input.define_singleton_method(:tty?) { false }
    out, err = StringIO.new, StringIO.new
    code = klass.new(argv, stdin: input, stdout: out, stderr: err,
                     env: { "ORBITA_TOKEN" => token, "ORBITA_URL" => "http://gw.test" }, transport: RackTransport).run
    [ code, out.string, err.string ]
  end
end

RSpec.configure { |c| c.include CliHelpers }
