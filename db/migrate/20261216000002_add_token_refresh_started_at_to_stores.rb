class AddTokenRefreshStartedAtToStores < ActiveRecord::Migration[8.1]
  def change
    add_column :stores, :token_refresh_started_at, :datetime
  end
end
