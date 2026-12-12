# Base32 (RFC 4648, sem padding): formato dos segredos TOTP que os apps autenticadores leem.
module Base32
  ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567".freeze

  module_function

  def encode(bytes)
    bytes.unpack1("B*").scan(/.{1,5}/).map { |chunk| ALPHABET[chunk.ljust(5, "0").to_i(2)] }.join
  end

  def decode(text)
    bits = text.to_s.upcase.delete("=").each_char.map do |c|
      idx = ALPHABET.index(c) or raise ArgumentError, "base32 inválido"
      idx.to_s(2).rjust(5, "0")
    end.join
    [ bits[0, bits.length - (bits.length % 8)] ].pack("B*")
  end
end
