# Registro dos adapters de modelo. Trocar um modelo simulado por um real = novo adapter aqui.
module LlmAdapters
  def self.registry
    { "orbita-lite" => OrbitaLite.new, "orbita-pro" => OrbitaPro.new }
  end

  def self.fetch(name) = registry.fetch(name)
end
