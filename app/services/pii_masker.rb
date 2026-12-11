# Mascara CPF e e-mail ANTES de o texto ir para roteamento, banco ou modelo.
# O mesmo valor recebe sempre o mesmo marcador dentro de um texto ([EMAIL_1] ... [EMAIL_1]).
class PiiMasker
  Result = Data.define(:text, :count)

  EMAIL = /\b[\w.+-]+@[\w-]+(?:\.[\w-]+)+\b/
  # CPF formatado ou 11 dígitos seguidos, sem dígitos colados antes/depois.
  CPF = /(?<!\d)(?:\d{3}\.\d{3}\.\d{3}-\d{2}|\d{11})(?!\d)/

  def self.call(text) = new.call(text)

  def self.valid_cpf?(raw)
    digits = raw.to_s.delete("^0-9").chars.map(&:to_i)
    return false unless digits.size == 11
    return false if digits.uniq.size == 1 # 000.000.000-00, 111..., etc.

    check = ->(base) {
      sum = base.each_with_index.sum { |d, i| d * (base.size + 1 - i) }
      rest = (sum * 10) % 11
      rest == 10 ? 0 : rest
    }
    check.(digits[0, 9]) == digits[9] && check.(digits[0, 10]) == digits[10]
  end

  def call(text)
    @tokens = {}
    @counters = Hash.new(0)
    @occurrences = 0

    masked = text.to_s.gsub(EMAIL) { |m| token_for(:EMAIL, m.downcase) }
    masked = masked.gsub(CPF) { |m| self.class.valid_cpf?(m) ? token_for(:CPF, m.delete("^0-9")) : m }

    Result.new(text: masked, count: @occurrences)
  end

  private

  def token_for(kind, normalized)
    @occurrences += 1
    @tokens[[ kind, normalized ]] ||= "[#{kind}_#{@counters[kind] += 1}]"
  end
end
