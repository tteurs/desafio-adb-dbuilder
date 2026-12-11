# Estimativa grosseira e determinística (≈ 4 caracteres por token). Suficiente para roteamento e custo simulado.
module TokenCounter
  def self.estimate(text) = (text.to_s.length / 4.0).ceil
end
