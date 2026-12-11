# frozen_string_literal: true

class NewsletterSubscribersController < ApplicationController
  # Bots suscribían correos ajenos (dic 2026): cupo por IP y campo trampa.
  THROTTLE = IpThrottle.new('newsletter', limit: 3, period: 1.hour)

  def create
    if params[:website].present?
      BlockedAttempt.track(request, kind: 'newsletter', reason: 'honeypot')
      return redirect_back(fallback_location: root_path, notice: '¡Gracias por suscribirte!')
    end

    ip = ClientIp.from(request)
    unless THROTTLE.allowed?(ip)
      BlockedAttempt.track(request, kind: 'newsletter', reason: 'throttled')
      return redirect_back(fallback_location: root_path, alert: 'Demasiados intentos. Intenta de nuevo más tarde.')
    end

    @subscriber = NewsletterSubscriber.find_or_initialize_by(email: subscriber_params[:email]&.downcase&.strip)

    if @subscriber.new_record?
      @subscriber.subscribed_at = Time.current
      @subscriber.ip_address = ip
      if @subscriber.save
        THROTTLE.record(ip)
        respond_to do |format|
          format.html { redirect_back fallback_location: root_path, notice: '¡Gracias por suscribirte! Recibirás nuestras novedades.' }
          format.turbo_stream { flash.now[:notice] = '¡Gracias por suscribirte!' }
        end
      else
        respond_to do |format|
          format.html { redirect_back fallback_location: root_path, alert: @subscriber.errors.full_messages.first }
          format.turbo_stream { flash.now[:alert] = @subscriber.errors.full_messages.first }
        end
      end
    elsif @subscriber.unsubscribed_at.present?
      @subscriber.subscribe!
      respond_to do |format|
        format.html { redirect_back fallback_location: root_path, notice: '¡Te has re-suscrito exitosamente!' }
        format.turbo_stream { flash.now[:notice] = '¡Te has re-suscrito!' }
      end
    else
      respond_to do |format|
        format.html { redirect_back fallback_location: root_path, notice: 'Ya estás suscrito a nuestro newsletter.' }
        format.turbo_stream { flash.now[:notice] = 'Ya estás suscrito.' }
      end
    end
  end

  private

  def subscriber_params
    params.expect(newsletter_subscriber: [:email])
  end
end
