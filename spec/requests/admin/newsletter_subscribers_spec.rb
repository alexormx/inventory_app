# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin suscriptores del boletín', type: :request do
  let(:admin) { create(:user, :admin) }
  let!(:customer) { create(:user, email: 'ana@example.com') }
  let!(:ana) { NewsletterSubscriber.create!(email: 'ana@example.com', subscribed_at: 1.day.ago, ip_address: '9.8.7.6') }
  let!(:luis) do
    NewsletterSubscriber.create!(email: 'luis@example.com', subscribed_at: 2.days.ago, unsubscribed_at: 1.hour.ago)
  end

  before { sign_in admin }

  it 'lista correo, estado y la cuenta ligada' do
    get admin_newsletter_subscribers_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('Suscriptores del boletín', 'ana@example.com', 'luis@example.com',
                                     'Activa', 'Dada de baja', admin_user_path(customer), '9.8.7.6')
  end

  it 'filtra por estado y busca por correo' do
    get admin_newsletter_subscribers_path(status: 'unsubscribed')
    expect(response.body).to include('luis@example.com')
    expect(response.body).not_to include('ana@example.com')

    get admin_newsletter_subscribers_path(q: '9.8.7')
    expect(response.body).to include('ana@example.com')
    expect(response.body).not_to include('luis@example.com')

    get admin_newsletter_subscribers_path(q: 'ANA')
    expect(response.body).to include('ana@example.com')
    expect(response.body).not_to include('luis@example.com')
  end

  it 'borra una suscripción' do
    expect { delete admin_newsletter_subscriber_path(luis) }.to change(NewsletterSubscriber, :count).by(-1)
    expect(response).to redirect_to(admin_newsletter_subscribers_path)
  end

  it 'no deja entrar a clientes' do
    sign_out admin
    sign_in customer
    get admin_newsletter_subscribers_path
    expect(response).not_to have_http_status(:ok)
  end
end
