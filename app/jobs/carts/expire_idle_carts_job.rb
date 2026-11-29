# frozen_string_literal: true

module Carts
  # Vence los carritos durables con líneas que llevan ShoppingCart::IDLE_TTL
  # sin cambios, para liberar sus piezas aunque el cliente no regrese, y cierra
  # como `cleared` los que llevan ese tiempo vacíos. Nunca toca órdenes de venta.
  class ExpireIdleCartsJob < ApplicationJob
    queue_as :default

    def perform
      expired = 0
      idle.where(id: ShoppingCartItem.select(:shopping_cart_id))
          .find_each { |cart| expired += 1 if ShoppingCarts::ExpireCart.call(cart) }
      closed_empty = 0
      idle.where.not(id: ShoppingCartItem.select(:shopping_cart_id))
          .find_each { |cart| closed_empty += 1 if ShoppingCarts::ExpireCart.close_empty(cart) }
      Rails.logger.info("[Carts::ExpireIdleCartsJob] expired=#{expired} closed_empty=#{closed_empty}")
      expired + closed_empty
    end

    private

    def idle
      ShoppingCart.where(status: 'active').where(last_activity_at: ...ShoppingCart::IDLE_TTL.ago)
    end
  end
end
