# frozen_string_literal: true

class CreateApiKeys < ActiveRecord::Migration[7.2]
  def change
    create_table :api_keys, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.references :created_by, type: :uuid, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.string :kind, null: false, default: 'service'
      t.string :token_digest, null: false, index: { unique: true }
      t.string :token_prefix, null: false
      t.string :scopes, array: true, null: false, default: []
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.datetime :last_used_at
      t.inet :last_used_ip

      t.timestamps
    end
  end
end
