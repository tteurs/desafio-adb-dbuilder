# Adapters de modelo. O catálogo (LlmModel) diz qual adapter gera o texto e quanto custa cada token;
# trocar um modelo simulado por um real = novo adapter aqui + linha no catálogo.
module LlmAdapters
  CLASSES = { "orbita_lite" => "LlmAdapters::OrbitaLite", "orbita_pro" => "LlmAdapters::OrbitaPro" }.freeze

  def self.for(model)
    CLASSES.fetch(model.adapter).constantize.new(
      name: model.key, price_in_per_1k: model.price_in_per_1k, price_out_per_1k: model.price_out_per_1k
    )
  end

  def self.fetch(key) = self.for(LlmModel.find_by!(key:))
end
