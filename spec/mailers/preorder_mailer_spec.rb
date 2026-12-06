# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PreorderMailer, type: :mailer do
  it 'sale desde el remitente verificado de la tienda' do
    reservation = create(:preorder_reservation, :assigned)
    expect(described_class.assigned(reservation.id).from).to eq(['soporte@pasatiempos.com.mx'])
  end
end
