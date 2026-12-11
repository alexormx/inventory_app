# frozen_string_literal: true

# Intentos de registro o suscripción que frenamos (límite por IP o campo
# trampa), acumulados por IP para poder bloquearlas luego en Cloudflare.
class BlockedAttempt < ApplicationRecord
  KINDS = %w[signup newsletter].freeze
  REASONS = %w[throttled honeypot].freeze
  KIND_LABELS = { 'signup' => 'Registro', 'newsletter' => 'Boletín' }.freeze
  REASON_LABELS = { 'throttled' => 'Límite por IP', 'honeypot' => 'Campo trampa' }.freeze

  validates :ip_address, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :reason, inclusion: { in: REASONS }

  # Suma un intento de forma atómica; nunca rompe la petición del visitante.
  def self.track(request, kind:, reason:)
    now = Time.current
    upsert(
      { ip_address: ClientIp.from(request), country: request.headers['CF-IPCountry'].presence,
        kind: kind, reason: reason, attempts_count: 1, last_attempt_at: now, created_at: now, updated_at: now },
      unique_by: %i[ip_address kind reason],
      on_duplicate: Arel.sql(
        'attempts_count = blocked_attempts.attempts_count + 1, last_attempt_at = EXCLUDED.last_attempt_at, ' \
        'updated_at = EXCLUDED.updated_at, country = COALESCE(EXCLUDED.country, blocked_attempts.country)'
      )
    )
  rescue StandardError => e
    Rails.logger.warn("BlockedAttempt.track falló: #{e.class}: #{e.message}")
  end
end
