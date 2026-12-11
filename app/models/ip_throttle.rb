# frozen_string_literal: true

# Cupo de acciones por IP en una ventana de tiempo (registro de cuentas,
# boletín). Cuenta sólo las acciones que sí ocurrieron: un intento fallido
# no gasta el cupo.
class IpThrottle
  class << self
    attr_writer :store

    # En pruebas Rails.cache es :null_store; las specs del cupo inyectan uno.
    def store
      @store || Rails.cache
    end
  end

  def initialize(name, limit:, period:)
    @name = name
    @limit = limit
    @period = period
  end

  def allowed?(ip)
    self.class.store.read(key(ip)).to_i < @limit
  end

  def record(ip)
    self.class.store.increment(key(ip), 1, expires_in: @period)
  end

  private

  def key(ip)
    "ip_throttle:#{@name}:#{ip}"
  end
end
