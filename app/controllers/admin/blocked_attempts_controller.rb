# frozen_string_literal: true

module Admin
  # IPs que chocaron con el límite o el campo trampa al registrarse o
  # suscribirse; sirve para armar la lista de bloqueo de Cloudflare.
  class BlockedAttemptsController < ApplicationController
    before_action :authenticate_user!
    before_action :authorize_admin!

    def index
      @min = params[:min].to_i.clamp(1, 1_000_000)
      rows = BlockedAttempt.group(:ip_address)
                           .having('SUM(attempts_count) >= ?', @min)
                           .order(Arel.sql('SUM(attempts_count) DESC'))
                           .limit(200)
                           .pluck(:ip_address, Arel.sql('MAX(country)'), Arel.sql('SUM(attempts_count)'),
                                  Arel.sql('MAX(last_attempt_at)'))
      details = BlockedAttempt.where(ip_address: rows.map(&:first)).group_by(&:ip_address)
      @ips = rows.map do |ip, country, total, last|
        { ip: ip, country: country, total: total, last: last, details: details[ip] || [] }
      end
    end
  end
end
