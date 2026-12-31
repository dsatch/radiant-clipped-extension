require "rails/test_helper"

# The old extension's tables, on a site moving from it.
class MigrationTest < ActiveSupport::TestCase
  include AssetFixtures

  # MySQL can't roll back a change to a table, so there these tests aren't in
  # a transaction, and have a database of their own (rake test:migration).
  self.use_transactional_tests = ActiveRecord::Base.connection.supports_ddl_transactions?

  test "the migration leaves an old site's tables and settings alone" do
    photo = asset
    page.page_attachments.create!(asset: photo)
    RadiantClipped::ConfigRow.find_by(key: "assets.insertion_size").update!(value: "small")
    RadiantClipped::ConfigRow.where(key: "assets.display_size").delete_all
    require RadiantClipped::Engine.root.join("db/migrate/20261222000003_create_assets.rb")
    ActiveRecord::Migration.suppress_messages { CreateAssets.new.up }
    assert_equal [1, 1], [RadiantClipped::Asset.count, RadiantClipped::PageAttachment.count]
    assert_equal %w[small normal], %w[insertion_size display_size].map { RadiantClipped::ConfigRow.find_by(key: "assets.#{_1}").value }
  end

  test "a site that already has the extension gets the settings added since" do
    RadiantClipped::ConfigRow.where(key: "assets.shrink_large_pictures?").delete_all
    RadiantClipped::ConfigRow.find_by(key: "assets.max_asset_size").update!(value: "10")
    require RadiantClipped::Engine.root.join("db/migrate/20270101000001_add_shrink_large_pictures_setting.rb")
    up = -> { ActiveRecord::Migration.suppress_messages { AddShrinkLargePicturesSetting.new.up } }
    stored = -> { %w[shrink_large_pictures? max_asset_size].map { |key| RadiantClipped::ConfigRow.find_by(key: "assets.#{key}").value } }
    up.call
    assert_equal %w[true 10], stored.call
    { "" => "true", "false" => "false" }.each do |before, after|
      RadiantClipped::ConfigRow.find_by(key: "assets.shrink_large_pictures?").update!(value: before)
      up.call
      assert_equal after, stored.call.first
    end
  end
end
