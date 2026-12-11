module Money
  def self.format(value) = Kernel.format("%.6f", BigDecimal(value.to_s))
end
