namespace :evals do
  desc "Roda os evals (evals/cases.yml ou EVALS_FILE) e sai com erro se a nota ficar abaixo do mínimo"
  task run: :environment do
    report = Evals::Runner.new(Evals::Runner.load(ENV.fetch("EVALS_FILE", Evals::Runner::DEFAULT_FILE))).call
    Evals::Printer.call(report)
    exit(1) unless report.passed?
  end
end
