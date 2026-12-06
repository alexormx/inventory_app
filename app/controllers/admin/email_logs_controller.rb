# frozen_string_literal: true

module Admin
  # Bitácora de correos enviados por la app (ver EmailLogging).
  class EmailLogsController < ApplicationController
    before_action :authenticate_user!
    before_action :authorize_admin!

    def index
      @status_filter = params[:status].to_s.strip
      @q = params[:q].to_s.strip

      @email_logs = EmailLog.recent.includes(:sale_order)
                            .with_display_status(@status_filter)
                            .search(@q)
                            .page(params[:page]).per(25)
    end

    def show
      @email_log = EmailLog.find(params[:id])
    end
  end
end
