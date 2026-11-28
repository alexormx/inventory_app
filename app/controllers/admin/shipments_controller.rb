# frozen_string_literal: true

module Admin
  class ShipmentsController < ApplicationController
    before_action :authenticate_user!
    before_action :authorize_admin!
    before_action :set_sale_order
    before_action :set_shipment, only: %i[edit update destroy]

    def new
      @shipment = @sale_order.build_shipment(@sale_order.requested_shipment_attributes)
      render partial: 'admin/shipments/form', locals: { shipment: @shipment, sale_order: @sale_order }
    end

    def edit
      @shipment = @sale_order.shipment || @sale_order.build_shipment
      render partial: 'admin/shipments/form', locals: { shipment: @shipment, sale_order: @sale_order }
    end

    def create
      if @sale_order.shipment.present?
        @shipment = @sale_order.shipment
        @shipment.errors.add(:base, 'Shipment already exists')
        render partial: 'admin/shipments/form', locals: { shipment: @shipment, sale_order: @sale_order }, status: :unprocessable_entity
        return
      end

      @shipment = Shipment.new(shipment_params)
      @shipment.sale_order = @sale_order
      @shipment.require_assigned_pieces = true

      if @shipment.save
        @sale_order.reload # ✅ Ensure shipment is attached and loaded
        respond_to do |format|
          format.turbo_stream
          format.html { redirect_to admin_sale_order_path(@sale_order), notice: 'Shipment created' }
        end
      else
        render partial: 'admin/shipments/form', locals: { shipment: @shipment, sale_order: @sale_order }, status: :unprocessable_entity
      end
    end

    def update
      @shipment.require_assigned_pieces = true
      if @shipment.update(shipment_params)
        # Recarga la orden para reflejar cambios de estado y totales
        @sale_order.reload
        respond_to do |format|
          format.turbo_stream # 🚀 Rails usará views/admin/shipments/update.turbo_stream.erb
          format.html { redirect_to admin_sale_order_path(@sale_order), notice: 'Shipment updated successfully' }
        end
      else
        respond_to do |format|
          format.turbo_stream do
            render partial: 'admin/shipments/form',
                   locals: { shipment: @shipment, sale_order: @sale_order },
                   status: :unprocessable_entity
          end
          format.html do
            flash.now[:alert] = 'Error updating shipment'
            render :edit, status: :unprocessable_entity
          end
        end
      end
    end

    def destroy
      head :not_found and return if @shipment.nil?

      if @shipment.destroy
        @sale_order.reload
        respond_to do |format|
          format.turbo_stream
          format.html { redirect_to admin_sale_order_path(@sale_order), notice: 'Shipment deleted' }
        end
      else
        respond_to do |format|
          format.turbo_stream do
            render partial: 'admin/shipments/info', locals: { sale_order: @sale_order }, status: :unprocessable_entity
          end
          format.html { redirect_to admin_sale_order_path(@sale_order), alert: 'Could not delete shipment' }
        end
      end
    end

    private

    def set_sale_order
      @sale_order = SaleOrder.find(params[:sale_order_id])
    end

    def set_shipment
      @shipment = @sale_order.shipment
    end

    def shipment_params
      params.expect(shipment: %i[tracking_number carrier status estimated_delivery actual_delivery shipping_cost
                                 allow_missing_pieces])
    end
  end
end
