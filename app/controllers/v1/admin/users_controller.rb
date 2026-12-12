module V1
  module Admin
    class UsersController < BaseController
      def index
        render json: { data: Current.tenant.users.order(:name).map(&:as_admin_json) }
      end

      # O token aparece só nesta resposta; no banco fica o SHA-256 (SDD §14.1).
      def create
        token = User.generate_token
        user = Current.tenant.users.new(params.permit(:name, :email))
        assign_role(user)
        user.team = team_param if params.key?(:team_id)
        user.api_token = token
        user.save!
        audit!("admin.user.created", user_id: user.id, role: user.role, team_id: user.team_id)
        render status: :created, json: user.as_admin_json.merge(api_token: token)
      end

      def update
        user = Current.tenant.users.find(params[:id])
        user.assign_attributes(params.permit(:name))
        assign_role(user)
        user.team = team_param if params.key?(:team_id)
        user.disabled_at = (ActiveModel::Type::Boolean.new.cast(params[:disabled]) ? Time.current : nil) if params.key?(:disabled)
        return if guard_self_and_last_admin(user)

        user.save!
        audit!("admin.user.updated", user_id: user.id, fields: user.saved_changes.keys - %w[updated_at])
        render json: user.as_admin_json
      end

      def rotate_token
        user = Current.tenant.users.find(params[:id])
        token = User.generate_token
        user.update!(api_token: token)
        audit!("admin.user.token_rotated", user_id: user.id)
        render json: user.as_admin_json.merge(api_token: token)
      end

      private

      # Papel definido de forma explícita: só o admin chega aqui, e User valida member/admin.
      def assign_role(user)
        user.role = params[:role].to_s if params.key?(:role)
      end

      # Equipe sempre buscada dentro do tenant: id de outro tenant vira 404.
      def team_param = Current.tenant.teams.find(params[:team_id])

      def guard_self_and_last_admin(user)
        if user == Current.user && user.disabled_at_changed? && user.disabled?
          return render_error(:unprocessable_content, "invalid_request", "Você não pode desativar a si mesmo.") || true
        end
        losing_admin = user.role_was == "admin" && (!user.admin? || user.disabled?) && user.disabled_at_was.nil?
        others = Current.tenant.users.active.where(role: "admin").where.not(id: user.id).exists?
        if losing_admin && !others
          return render_error(:unprocessable_content, "invalid_request", "A empresa precisa de pelo menos um admin ativo.") || true
        end
        false
      end
    end
  end
end
