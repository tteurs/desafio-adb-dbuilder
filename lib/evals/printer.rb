module Evals
  module Printer
    module_function

    def call(report, io: $stdout)
      io.puts format("%-4s %-38s %-12s %10s", "", "caso", "modelo", "custo USD")
      report.results.each do |r|
        io.puts format("%-4s %-38s %-12s %10s", r.passed? ? "ok" : "FAIL", r.name[0, 38], r.model, Money.format(r.cost_usd))
        r.failures.each { |f| io.puts "       - #{f}" }
      end
      total = report.results.size
      ok = report.results.count(&:passed?)
      io.puts
      io.puts format("Nota: %d/%d = %.1f%% (mínimo %.0f%%) => %s", ok, total, report.score * 100,
                     report.min_score * 100, report.passed? ? "APROVADO" : "REPROVADO")
    end
  end
end
