# frozen_string_literal: true

module Users
  # Igual que el de Devise salvo "Eliminar mi cuenta": un cliente con pedidos
  # no se puede borrar (restrict_with_error), así que se anonimiza.
  class RegistrationsController < Devise::RegistrationsController
    # Bots registraban cientos de correos ajenos para mandarles la
    # confirmación (dic 2026): una cuenta por IP por hora y campo trampa.
    SIGNUP_THROTTLE = IpThrottle.new('signup', limit: 1, period: 1.hour)

    before_action :discard_bot_signup, only: :create
    before_action :throttle_signup, only: :create

    def create
      super do |user|
        SIGNUP_THROTTLE.record(ClientIp.from(request)) if user.persisted?
      end
    end

    # Marca las cuentas creadas por el propio cliente (no por admin ni API)
    # para poder dar seguimiento a las que no confirman su correo.
    def build_resource(hash = {})
      super
      return unless resource.new_record?

      resource.self_registered = true
      resource.signup_ip = ClientIp.from(request)
    end

    def destroy
      Users::AnonymizeAccount.call(resource)
      Devise.sign_out_all_scopes ? sign_out : sign_out(resource_name)
      set_flash_message! :notice, :destroyed
      respond_with_navigational(resource) do
        redirect_to after_sign_out_path_for(resource_name), status: Devise.responder.redirect_status
      end
    rescue Users::AnonymizeAccount::NotAllowed => e
      redirect_to edit_user_registration_path, alert: e.message
    end

    private

    # Respuesta de éxito para que el bot no note el descarte.
    def discard_bot_signup
      return if params[:website].blank?

      BlockedAttempt.track(request, kind: 'signup', reason: 'honeypot')
      redirect_to root_path, notice: t('devise.registrations.signed_up_but_unconfirmed')
    end

    def throttle_signup
      return if SIGNUP_THROTTLE.allowed?(ClientIp.from(request))

      BlockedAttempt.track(request, kind: 'signup', reason: 'throttled')
      redirect_to new_user_registration_path,
                  alert: 'Demasiados registros desde tu conexión. Intenta de nuevo en una hora.'
    end
  end
end
