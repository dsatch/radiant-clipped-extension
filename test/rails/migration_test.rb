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
    path = RadiantClipped::Engine.root.join("db/migrate").children.first
    require path
    ActiveRecord::Migration.suppress_messages { CreateAssets.new.up }
    assert_equal [1, 1], [RadiantClipped::Asset.count, RadiantClipped::PageAttachment.count]
    assert_equal %w[small normal], %w[insertion_size display_size].map { RadiantClipped::ConfigRow.find_by(key: "assets.#{_1}").value }
  end
end
