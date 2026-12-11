class AiRequest < ApplicationRecord
  CLIENTS = %w[office dev api].freeze
  TASK_TYPES = %w[summarize qa code_explain code_review general].freeze
  STATUSES = %w[completed blocked].freeze

  belongs_to :tenant
  belongs_to :team
  belongs_to :user

  validates :client, inclusion: { in: CLIENTS }
  validates :task_type, inclusion: { in: TASK_TYPES }
  validates :status, inclusion: { in: STATUSES }
  validates :prompt_masked, :model, presence: true

  scope :completed, -> { where(status: "completed") }
end
