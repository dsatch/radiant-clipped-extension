# The extension's tables as its eight old migrations (in legacy/db/migrate)
# left them. A site moving from the old extension already has them, so only
# what's missing is made. The files themselves are Active Storage's now:
# bring the old ones in with rake radiant_clipped:import_files.
class CreateAssets < ActiveRecord::Migration[8.0]
  def up
    create_table :assets, if_not_exists: true do |t|
      t.string   :caption
      t.string   :title
      t.string   :asset_file_name
      t.string   :asset_content_type
      t.integer  :asset_file_size
      t.integer  :created_by_id
      t.integer  :updated_by_id
      t.datetime :created_at
      t.datetime :updated_at
      t.string   :uuid
      t.integer  :original_width
      t.integer  :original_height
      t.string   :original_extension
    end
    create_table :page_attachments, if_not_exists: true do |t|
      t.integer :asset_id
      t.integer :page_id
      t.integer :position
    end
    add_index :page_attachments, :page_id, if_not_exists: true
    add_index :page_attachments, :asset_id, if_not_exists: true
    RadiantClipped::Settings.store_defaults
  end

  def down
    drop_table :page_attachments
    drop_table :assets
  end
end
