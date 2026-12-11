# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'IPs del usuario en el admin', type: :request do
  let(:admin) { create(:user, :admin) }

  it 'muestra la IP de registro, el último acceso y las IPs de navegación' do
    customer = create(:user, signup_ip: '2.26.150.154', current_sign_in_ip: '9.9.9.9',
                             last_sign_in_ip: '8.8.8.8', sign_in_count: 3)
    VisitorLog.create!(ip_address: '7.7.7.7', path: '/', user_id: customer.id, visit_count: 5,
                       last_visited_at: Time.current, country: 'MX')
    sign_in admin

    get admin_user_path(customer)

    expect(response.body).to include('IP de registro', '2.26.150.154', '9.9.9.9', '8.8.8.8', '7.7.7.7')
  end

  it 'indica cuando no hay IP registrada (cuentas anteriores)' do
    sign_in admin
    get admin_user_path(create(:user))
    expect(response.body).to include('IP de registro').and include('Sin registro')
  end
end
