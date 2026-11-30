# frozen_string_literal: true

require 'uri'
require 'capybara/selenium/driver'
require 'capybara/selenium/driver_specializations/chrome_driver'

# Capybara 3.40.0 (la última versión publicada) limpia el navegador entre
# ejemplos con `Storage.clearDataForOrigin(origin: '*')`. Chrome 158 ya no
# acepta '*' como origen y responde "invalid argument: * is not a valid URL",
# así que CADA ejemplo de sistema fallaba en su reset (142 de 145 en CI,
# 2026-11-28), sin que ningún código de la app interviniera.
#
# Aquí sólo se sustituye esa llamada: las cookies se borran para todo el
# navegador con Network.clearBrowserCookies y el almacenamiento (local storage)
# del origen real de la app, que se toma de la página abierta antes de que el
# reset navegue a about:blank. Funciona igual en Chrome viejos (local: 108).
# Quitar cuando Capybara publique una versión que no use el comodín.
module CapybaraChromeResetOrigin
  WILDCARD = '*'

  def reset!
    @reset_origin = current_page_origin if @browser
    super
  ensure
    @reset_origin = nil
  end

  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == 'Storage.clearDataForOrigin' && params[:origin] == WILDCARD

    super('Network.clearBrowserCookies')
    return if @reset_origin.nil?

    super('Storage.clearDataForOrigin', origin: @reset_origin, storageTypes: params[:storageTypes])
  end

  def current_page_origin
    uri = URI.parse(@browser.current_url.to_s)
    return unless %w[http https].include?(uri.scheme) && uri.host

    "#{uri.scheme}://#{uri.host}:#{uri.port}"
  rescue StandardError
    nil
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(CapybaraChromeResetOrigin)
