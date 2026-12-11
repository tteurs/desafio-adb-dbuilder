require "rails_helper"

# Gate de qualidade: o conjunto real de evals (evals/cases.yml) precisa ficar acima da nota mínima.
# Se uma mudança no roteador, na máscara ou nos modelos derrubar a nota, a suíte quebra.
RSpec.describe "Evals do gateway (evals/cases.yml)" do
  it "atinge a nota mínima" do
    report = Evals::Runner.new(Evals::Runner.load).call
    out = StringIO.new
    Evals::Printer.call(report, io: out)
    expect(report).to be_passed, out.string
  end
end
