require "digest"

# Catálogo de modelos (SDD §14.2). Preço e nível vêm daqui; o adapter só gera o texto.
class LlmModel < ApplicationRecord
  ADAPTERS = %w[orbita_lite orbita_pro].freeze
  TIERS = %w[lite pro].freeze
  STATUSES = %w[testing active deprecated].freeze
  ROUTABLE = %w[testing active].freeze
  EVAL_FIELDS = %w[adapter tier price_in_per_1k price_out_per_1k].freeze

  has_many :tenant_model_grants, dependent: :restrict_with_exception
  has_many :tenants, through: :tenant_model_grants
  has_many :model_policies, dependent: :restrict_with_exception
  has_many :eval_runs, dependent: :restrict_with_exception

  class EvalRequired < StandardError; end

  validates :key, presence: true, uniqueness: true, format: { with: /\A[a-z0-9][a-z0-9.\-]{1,62}\z/ }
  validates :display_name, :provider, :version, :data_region, presence: true
  validates :adapter, inclusion: { in: ADAPTERS }
  validates :tier, inclusion: { in: TIERS }
  validates :status, inclusion: { in: STATUSES }
  validates :price_in_per_1k, :price_out_per_1k, numericality: { greater_than_or_equal_to: 0 }
  validates :context_window, numericality: { only_integer: true, greater_than: 0 }

  # Mudou o que os evals medem num modelo ativo? Volta para teste até passar de novo (SDD §14.4).
  before_save :back_to_testing, if: -> { persisted? && status == "active" && !will_save_change_to_status? && (changed & EVAL_FIELDS).any? }

  scope :routable, -> { where(status: ROUTABLE) }
  scope :cheapest_first, -> { order(:price_out_per_1k, :price_in_per_1k, :key) }

  # Hash do que os evals medem: um eval aprovado só vale para esta combinação.
  def fingerprint
    Digest::SHA256.hexdigest([ adapter, tier, format("%.6f", price_in_per_1k), format("%.6f", price_out_per_1k) ].join("|"))
  end

  def routable? = ROUTABLE.include?(status)

  # Último eval aprovado para a configuração ATUAL do modelo (preço/adapter/nível).
  def passing_eval = eval_runs.where(passed: true, fingerprint:).order(created_at: :desc, id: :desc).first

  # Porta de entrada (SDD §14.4): só ativa com eval aprovado para esta exata configuração.
  def activate!
    raise EvalRequired, "Rode os evals e passe na nota mínima antes de ativar #{key}." unless passing_eval
    update!(status: "active")
  end

  def deprecate! = update!(status: "deprecated")

  def as_api_json
    { id:, key:, display_name:, provider:, version:, tier:, adapter:, status:, data_region:, context_window:,
      price_in_per_1k: Money.format(price_in_per_1k), price_out_per_1k: Money.format(price_out_per_1k) }
  end

  private

  def back_to_testing = self.status = "testing"
end
