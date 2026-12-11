# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Bitácora de intentos bloqueados', type: :request do
  around do |example|
    IpThrottle.store = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    IpThrottle.store = nil
  end

  let(:headers) { { 'CF-Connecting-IP' => '6.6.6.6', 'CF-IPCountry' => 'FI' } }

  def sign_up(email, extra: {})
    post user_registration_path,
         params: { user: { email: email, password: 'password123', password_confirmation: 'password123' } }.merge(extra),
         headers: headers
  end

  def subscribe(email, extra: {})
    post newsletter_subscribers_path, params: { newsletter_subscriber: { email: email } }.merge(extra), headers: headers
  end

  it 'no registra nada en un registro normal' do
    expect { sign_up('ana@example.com') }.not_to change(BlockedAttempt, :count)
  end

  it 'cuenta los registros rechazados por límite, por IP y con país' do
    sign_up('ana@example.com')
    sign_up('luis@example.com')
    sign_up('eva@example.com')

    attempt = BlockedAttempt.find_by!(ip_address: '6.6.6.6', kind: 'signup', reason: 'throttled')
    expect(attempt.attempts_count).to eq(2)
    expect(attempt.country).to eq('FI')
    expect(attempt.last_attempt_at).to be_within(1.minute).of(Time.current)
  end

  it 'registra el campo trampa del registro' do
    sign_up('bot@example.com', extra: { website: 'x' })
    expect(BlockedAttempt.find_by!(ip_address: '6.6.6.6', kind: 'signup', reason: 'honeypot').attempts_count).to eq(1)
  end

  it 'registra los intentos bloqueados del boletín' do
    4.times { |i| subscribe("s#{i}@example.com") }
    subscribe('bot@example.com', extra: { website: 'x' })

    expect(BlockedAttempt.find_by!(ip_address: '6.6.6.6', kind: 'newsletter', reason: 'throttled').attempts_count).to eq(1)
    expect(BlockedAttempt.find_by!(ip_address: '6.6.6.6', kind: 'newsletter', reason: 'honeypot').attempts_count).to eq(1)
  end

  describe 'pantalla de admin' do
    let(:admin) { create(:user, :admin) }

    before do
      BlockedAttempt.create!(ip_address: '6.6.6.6', country: 'FI', kind: 'signup', reason: 'throttled',
                             attempts_count: 39, last_attempt_at: 1.hour.ago)
      BlockedAttempt.create!(ip_address: '6.6.6.6', country: 'FI', kind: 'newsletter', reason: 'honeypot',
                             attempts_count: 2, last_attempt_at: 2.hours.ago)
      BlockedAttempt.create!(ip_address: '7.7.7.7', country: 'US', kind: 'newsletter', reason: 'throttled',
                             attempts_count: 5, last_attempt_at: 1.day.ago)
      sign_in admin
    end

    it 'agrupa por IP con el total, ordenado de más a menos' do
      get admin_blocked_attempts_path
      expect(response).to have_http_status(:ok)
      body = response.body
      expect(body).to include('Intentos bloqueados', 'FI', 'US', '41')
      expect(body.index('6.6.6.6')).to be < body.index('7.7.7.7')
    end

    it 'filtra por mínimo de intentos' do
      get admin_blocked_attempts_path(min: 10)
      expect(response.body).to include('6.6.6.6')
      expect(response.body).not_to include('7.7.7.7')
    end

    it 'no deja entrar a clientes' do
      sign_out admin
      sign_in create(:user)
      get admin_blocked_attempts_path
      expect(response).not_to have_http_status(:ok)
    end
  end
end
