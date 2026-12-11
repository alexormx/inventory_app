# frozen_string_literal: true

# IP real del visitante. El sitio pasa por Cloudflare, así que
# request.remote_ip es la IP de Cloudflare, no la del cliente.
module ClientIp
  def self.from(request)
    request.headers['CF-Connecting-IP'].presence ||
      request.headers['X-Forwarded-For']&.split(',')&.first&.strip.presence ||
      request.remote_ip
  end
end
