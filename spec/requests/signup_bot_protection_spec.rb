# frozen_string_literal: true

require 'rails_helper'

RSpec::Matchers.define_negated_matcher :not_change, :change unless RSpec::Matchers.method_defined?(:not_change)

RSpec.describe 'Protección del registro contra bots', type: :request do
  around do |example|
    IpThrottle.store = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    IpThrottle.store = nil
  end

  def sign_up(email, ip: '1.2.3.4', extra: {}, password: 'Password123!')
    post user_registration_path,
         params: { user: { email: email, password: password, password_confirmation: password } }.merge(extra),
         headers: { 'CF-Connecting-IP' => ip }
  end

  describe 'una cuenta por IP por hora' do
    it 'permite la primera cuenta y guarda la IP de registro' do
      expect { sign_up('ana@example.com') }.to change(User, :count).by(1)
      expect(User.find_by(email: 'ana@example.com').signup_ip).to eq('1.2.3.4')
    end

    it 'rechaza la segunda cuenta desde la misma IP sin mandar correo' do
      sign_up('ana@example.com')
      expect { sign_up('luis@example.com') }
        .to not_change(User, :count).and(not_change { ActionMailer::Base.deliveries.size })
      expect(response).to redirect_to(new_user_registration_path)
      expect(flash[:alert]).to include('Demasiados registros')
    end

    it 'permite otra IP' do
      sign_up('ana@example.com')
      expect { sign_up('luis@example.com', ip: '5.6.7.8') }.to change(User, :count).by(1)
    end

    it 'vuelve a permitir pasada una hora' do
      sign_up('ana@example.com')
      travel 61.minutes do
        expect { sign_up('luis@example.com') }.to change(User, :count).by(1)
      end
    end

    it 'un intento fallido no gasta el cupo' do
      sign_up('ana@example.com', password: 'x')
      expect { sign_up('ana@example.com') }.to change(User, :count).by(1)
    end
  end

  describe 'campo oculto' do
    it 'descarta el registro si viene lleno, aparentando éxito' do
      expect { sign_up('bot@example.com', extra: { website: 'http://spam.example' }) }
        .to not_change(User, :count).and(not_change { ActionMailer::Base.deliveries.size })
      expect(response).to redirect_to(root_path)
    end

    it 'el formulario lo incluye oculto' do
      get new_user_registration_path
      expect(response.body).to match(/name="website"[^>]*tabindex="-1"|tabindex="-1"[^>]*name="website"/)
    end
  end

  describe 'IPs de inicio de sesión' do
    it 'guarda la IP real (Cloudflare) al entrar' do
      user = create(:user)
      post user_session_path, params: { user: { email: user.email, password: 'password123' } },
                              headers: { 'CF-Connecting-IP' => '9.9.9.9' }
      expect(user.reload).to have_attributes(current_sign_in_ip: '9.9.9.9', sign_in_count: 1)
    end
  end
end

RSpec.describe 'Protección del boletín contra bots', type: :request do
  around do |example|
    IpThrottle.store = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    IpThrottle.store = nil
  end

  def subscribe(email, ip: '1.2.3.4', extra: {})
    post newsletter_subscribers_path, params: { newsletter_subscriber: { email: email } }.merge(extra),
                                      headers: { 'CF-Connecting-IP' => ip }
  end

  it 'permite 3 suscripciones por IP por hora y rechaza la cuarta' do
    3.times { |i| subscribe("s#{i}@example.com") }
    expect { subscribe('s4@example.com') }.not_to change(NewsletterSubscriber, :count)
    expect(NewsletterSubscriber.count).to eq(3)
  end

  it 'guarda la IP del suscriptor' do
    subscribe('ana@example.com', ip: '9.8.7.6')
    expect(NewsletterSubscriber.find_by(email: 'ana@example.com').ip_address).to eq('9.8.7.6')
  end

  it 'descarta la suscripción con el campo oculto lleno' do
    expect { subscribe('bot@example.com', extra: { website: 'x' }) }.not_to change(NewsletterSubscriber, :count)
  end
end
