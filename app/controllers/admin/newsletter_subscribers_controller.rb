# frozen_string_literal: true

module Admin
  # Suscriptores del boletín (formulario de la portada).
  class NewsletterSubscribersController < ApplicationController
    before_action :authenticate_user!
    before_action :authorize_admin!

    def index
      @status_filter = params[:status].to_s.strip
      @q = params[:q].to_s.strip

      scope = NewsletterSubscriber.order(created_at: :desc, id: :desc)
      scope = scope.active if @status_filter == 'active'
      scope = scope.where.not(unsubscribed_at: nil) if @status_filter == 'unsubscribed'
      if @q.present?
        like = "%#{NewsletterSubscriber.sanitize_sql_like(@q)}%"
        scope = scope.where('email ILIKE :q OR ip_address ILIKE :q', q: like)
      end

      @subscribers = scope.page(params[:page]).per(50)
      @users_by_email = User.where(email: @subscribers.map(&:email)).index_by(&:email)
      @active_count = NewsletterSubscriber.active.count
    end

    def destroy
      subscriber = NewsletterSubscriber.find(params[:id])
      subscriber.destroy!
      redirect_to admin_newsletter_subscribers_path, notice: "Se borró la suscripción de #{subscriber.email}."
    end
  end
end
