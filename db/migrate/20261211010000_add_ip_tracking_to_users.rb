# frozen_string_literal: true

# IP de registro y campos de Devise :trackable (último/anterior inicio de
# sesión), para rastrear cuentas creadas por bots.
class AddIpTrackingToUsers < ActiveRecord::Migration[8.0]
  def change
    change_table :users, bulk: true do |t|
      t.string :signup_ip
      t.integer :sign_in_count, default: 0, null: false
      t.datetime :current_sign_in_at
      t.datetime :last_sign_in_at
      t.string :current_sign_in_ip
      t.string :last_sign_in_ip
    end
    add_index :users, :signup_ip
  end
end
