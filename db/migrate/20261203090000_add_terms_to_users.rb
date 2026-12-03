# frozen_string_literal: true

class AddTermsToUsers < ActiveRecord::Migration[7.2]
  def change
    add_column :users, :terms_version, :string
    add_column :users, :terms_accepted_at, :datetime
  end
end
