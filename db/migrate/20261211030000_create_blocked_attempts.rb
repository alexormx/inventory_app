# frozen_string_literal: true

class CreateBlockedAttempts < ActiveRecord::Migration[8.0]
  def change
    create_table :blocked_attempts do |t|
      t.string :ip_address, null: false
      t.string :country
      t.string :kind, null: false
      t.string :reason, null: false
      t.integer :attempts_count, null: false, default: 0
      t.datetime :last_attempt_at, null: false
      t.timestamps
    end
    add_index :blocked_attempts, %i[ip_address kind reason], unique: true
    add_index :blocked_attempts, :last_attempt_at
  end
end
