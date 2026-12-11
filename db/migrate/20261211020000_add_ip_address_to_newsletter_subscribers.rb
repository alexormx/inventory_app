# frozen_string_literal: true

class AddIpAddressToNewsletterSubscribers < ActiveRecord::Migration[8.0]
  def change
    add_column :newsletter_subscribers, :ip_address, :string
    add_index :newsletter_subscribers, :ip_address
  end
end
