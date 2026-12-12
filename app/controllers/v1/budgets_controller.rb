module V1
  class BudgetsController < ApplicationController
    before_action :require_user!
    def show
      team = Current.user.team
      render json: { team: team.name, month: Time.current.utc.strftime("%Y-%m") }.merge(BudgetStatus.for(team).as_json)
    end
  end
end
