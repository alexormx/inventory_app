# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Bitácora de correos', type: :mailer do
  let(:user) { create(:user, email: 'ana@example.com') }
  let(:order) { create(:sale_order, user: user) }

  it 'registra un correo de pedido como enviado y ligado al pedido' do
    mail = OrderConfirmationMailer.payment_confirmation(order).deliver_now
    log = EmailLog.last

    expect(log).to have_attributes(to: 'ana@example.com', mailer: 'OrderConfirmationMailer',
                                   mailer_action: 'payment_confirmation', sale_order_id: order.id,
                                   status: 'sent', subject: mail.subject)
    expect(log.sent_at).to be_present
    expect(log.html_body).to include('Recibimos tu pago')
    expect(log.text_body).to include('Recibimos tu pago')
    expect(log.label).to eq('Recibimos tu pago')
  end

  it 'no deja las cabeceras internas en el correo entregado' do
    OrderConfirmationMailer.payment_confirmation(order).deliver_now
    delivered = ActionMailer::Base.deliveries.last

    expect(delivered['X-Email-Log-Source']).to be_nil
    expect(delivered['X-Email-Log-Sale-Order']).to be_nil
  end

  it 'registra correos de Devise sin contenido' do
    user.send_reset_password_instructions
    log = EmailLog.find_by(mailer: 'Devise::Mailer', mailer_action: 'reset_password_instructions')

    expect(log.status).to eq('sent')
    expect(log.to).to eq('ana@example.com')
    expect(log.html_body).to be_nil
    expect(log.text_body).to be_nil
    expect(log.body_stored?).to be(false)
  end

  it 'no registra cuando el mailer no envía' do
    expect { OrderConfirmationMailer.mercado_pago_ticket(order).deliver_now }.not_to change(EmailLog, :count)
  end

  it 'envía aunque la bitácora falle' do
    allow(EmailLog).to receive(:create!).and_raise(ActiveRecord::StatementInvalid)

    expect { OrderConfirmationMailer.payment_confirmation(order).deliver_now }
      .to change { ActionMailer::Base.deliveries.size }.by(1)
  end

  it 'deja en sending el correo cuya entrega falla' do
    allow_any_instance_of(Mail::TestMailer).to receive(:deliver!).and_raise(Net::SMTPFatalError.new('boom'))

    expect { OrderConfirmationMailer.payment_confirmation(order).deliver_now }.to raise_error(Net::SMTPFatalError)
    expect(EmailLog.last.status).to eq('sending')
  end

  it 'sobrevive al borrado del pedido' do
    OrderConfirmationMailer.payment_confirmation(order).deliver_now
    log = EmailLog.last

    order.delete
    expect(log.reload.sale_order_id).to be_nil
  end
end
