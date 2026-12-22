require "rails/test_helper"

# A site moving from the old extension.
class MovingTest < ActiveSupport::TestCase
  include AssetFixtures

  test "old files are brought in, once, with their names, types and dates" do
    Dir.mktmpdir do |folder|
      photo, movie, gone = ["old photo.jpg", "clip.mov", "gone.pdf"].map do |name|
        RadiantClipped::Asset.insert({ title: name, asset_file_name: name, asset_content_type: name.end_with?("mov") ? "video/quicktime" : "image/jpeg",
                                       created_at: 5.years.ago, updated_at: 4.years.ago })
        RadiantClipped::Asset.last
      end
      { photo => picture("old photo.jpg"), movie => text_file("clip.mov") }.each do |old, file|
        FileUtils.mkdir_p("#{folder}/system/assets/#{old.id}/original")
        FileUtils.cp(file, "#{folder}/system/assets/#{old.id}/original/#{old.asset_file_name}")
      end
      result = RadiantClipped::FileImport.new(folder).run
      assert_equal [[photo, movie], 0, [gone]], result.to_a
      dates = photo.updated_at
      photo = RadiantClipped::Asset.find(photo.id)
      assert_equal [1200, 600, dates.to_i], [photo.original_width, photo.original_height, photo.updated_at.to_i]
      assert_equal File.binread(picture("old photo.jpg")), photo.blob_for.download
      assert_equal "/system/assets/#{photo.id}/normal/old%20photo_normal.jpg", photo.thumbnail("normal")
      assert photo.blob_for("normal")
      assert_equal "video/quicktime", RadiantClipped::Asset.find(movie.id).blob_for.content_type
      assert File.exist?("#{folder}/system/assets/#{photo.id}/original/old photo.jpg")
      assert_equal [[], 2, [gone]], RadiantClipped::FileImport.new(folder).run.to_a
    end
  end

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
