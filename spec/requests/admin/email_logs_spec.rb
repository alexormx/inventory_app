# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin correos enviados', type: :request do
  let(:admin) { create(:user, :admin) }
  let(:order) { create(:sale_order) }
  let!(:sent) do
    EmailLog.create!(to: 'ana@example.com', subject: 'Recibimos tu pago - Pedido', mailer: 'OrderConfirmationMailer',
                     mailer_action: 'payment_confirmation', sale_order: order, status: 'sent', sent_at: Time.current,
                     html_body: '<p>Hola Ana</p><script>alert(1)</script>')
  end
  let!(:stale) do
    EmailLog.create!(to: 'luis@example.com', subject: 'Confirmación', mailer: 'OrderConfirmationMailer',
                     mailer_action: 'order_confirmation', status: 'sending', created_at: 20.minutes.ago)
  end

  before { sign_in admin }

  it 'lista los correos con estado y enlace al pedido' do
    get admin_email_logs_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('Correos enviados', 'ana@example.com', 'Enviado', 'No enviado',
                                     admin_sale_order_path(order))
  end

  it 'filtra por estado y busca por correo o pedido' do
    get admin_email_logs_path(status: 'failed')
    expect(response.body).to include('luis@example.com')
    expect(response.body).not_to include('ana@example.com')

    get admin_email_logs_path(q: order.id)
    expect(response.body).to include('ana@example.com')
    expect(response.body).not_to include('luis@example.com')
  end

  it 'aísla el html en un iframe sandbox' do
    get admin_email_log_path(sent)
    expect(response.body).to match(/<iframe[^>]*sandbox=""/)
    expect(response.body).not_to include('<script>alert(1)</script>')
  end

  it 'avisa cuando el contenido no se guardó' do
    devise = EmailLog.create!(to: 'ana@example.com', subject: 'Reset', mailer: 'Devise::Mailer',
                              mailer_action: 'reset_password_instructions', status: 'sent')
    get admin_email_log_path(devise)
    expect(response.body).to include('Contenido no guardado por seguridad')
  end

  it 'no deja entrar a un cliente' do
    sign_in create(:user)
    get admin_email_logs_path
    expect(response).to redirect_to(root_path)
  end
end
