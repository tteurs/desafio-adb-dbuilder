class Tenant < ApplicationRecord
  has_many :teams, dependent: :restrict_with_exception
  has_many :users, dependent: :restrict_with_exception
  has_many :ai_requests, dependent: :restrict_with_exception
  has_many :audit_logs, dependent: :restrict_with_exception

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: true
end
