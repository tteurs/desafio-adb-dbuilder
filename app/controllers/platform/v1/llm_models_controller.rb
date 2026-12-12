module Platform
  module V1
    # Catálogo de modelos (SDD §14.2 e §14.4). Status só muda por activate/deprecate, nunca por PATCH.
    class LlmModelsController < BaseController
      before_action :require_ops!, except: %i[index show]
      before_action :set_model, except: %i[index create]

      def index
        render json: { data: LlmModel.order(:tier, :key).map(&:as_api_json) }
      end

      def show
        render json: @model.as_api_json.merge(
          passing_eval: @model.passing_eval.present?,
          eval_runs: @model.eval_runs.order(created_at: :desc, id: :desc).limit(5).map(&:as_api_json),
          tenants: @model.tenants.order(:name).pluck(:id, :name).map { |id, name| { id:, name: } }
        )
      end

      def create
        model = LlmModel.create!(model_params.merge(status: "testing"))
        audit!("platform.model.created", target: model, key: model.key)
        render status: :created, json: model.as_api_json
      end

      def update
        @model.update!(model_params)
        audit!("platform.model.updated", target: @model, fields: @model.saved_changes.keys - %w[updated_at], status: @model.status)
        render json: @model.as_api_json
      end

      def eval_runs
        run = EvaluateModel.call(@model, operator_id: current_operator.id)
        audit!("platform.model.evaluated", target: @model, eval_run_id: run.id, score: run.score.to_f, passed: run.passed)
        render status: :created, json: run.as_api_json
      end

      def activate
        @model.activate!
        audit!("platform.model.activated", target: @model)
        render json: @model.as_api_json
      rescue LlmModel::EvalRequired => e
        render_error(:unprocessable_content, "eval_required", e.message)
      end

      def deprecate
        @model.deprecate!
        audit!("platform.model.deprecated", target: @model)
        render json: @model.as_api_json
      end

      private

      def set_model = @model = LlmModel.find(params[:id])

      def model_params
        params.permit(:key, :display_name, :provider, :version, :adapter, :tier, :price_in_per_1k, :price_out_per_1k,
                      :context_window, :data_region)
      end
    end
  end
end
