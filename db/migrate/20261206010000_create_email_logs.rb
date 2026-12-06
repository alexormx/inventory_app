# frozen_string_literal: true

# Bitácora de cada correo que la app intenta enviar (ver
# EmailLogging::Interceptor / Observer).
class CreateEmailLogs < ActiveRecord::Migration[8.0]
  def change
    create_table :email_logs do |t|
      t.string :to
      t.string :cc
      t.string :bcc
      t.string :from
      t.string :subject
      t.string :mailer
      t.string :mailer_action
      # Los pedidos en blanco se borran (SaleOrders::DestroyBlankOrder): la
      # bitácora no debe impedirlo, sólo pierde el vínculo.
      t.references :sale_order, type: :string, foreign_key: { on_delete: :nullify }
      t.text :html_body
      t.text :text_body
      t.string :status, null: false, default: 'sending'
      t.datetime :sent_at
      t.string :message_id

      t.timestamps
    end

    add_index :email_logs, :created_at
    add_index :email_logs, :status
    add_index :email_logs, :message_id
  end
end
