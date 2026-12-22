require "rails/test_helper"

class AssetTest < ActiveSupport::TestCase
  include AssetFixtures
  include ActiveJob::TestHelper

  def opened(blob) = blob.open { |file| Vips::Image.new_from_file(file.path).then { [_1.width, _1.height, _1.getpoint(2, 2).first(3).map(&:round)] } }

  test "an upload keeps its name, type, size and dimensions, and is titled from its name" do
    photo = asset(picture("My photo (1).jpg"))
    assert_equal ["My_photo_1_.jpg", "image/jpeg", 1200, 600, ".jpg", "My_photo_1_"],
                 [photo.asset_file_name, photo.asset_content_type, photo.original_width, photo.original_height,
                  photo.original_extension, photo.title]
    assert_equal File.size(picture("My photo (1).jpg")), photo.asset_file_size
    assert photo.uuid.present?
    assert photo.image?
    refute photo.video?
    assert_equal "Kauri", asset(title: "Kauri").title
  end

  test "the type comes from the file, not what the browser says" do
    fake = asset(text_file("page.jpg", "<html><script>alert(1)</script></html>"))
    refute_equal "image/png", fake.asset_content_type
    assert_nil fake.original_width
  end

  test "a photo taken sideways has its size the right way up" do
    image = Vips::Image.new_from_file(picture("side.jpg")).mutate { _1.set_type!(GObject::GINT_TYPE, "orientation", 6) }
    image.write_to_file("#{AssetFixtures::FILES}/turned.jpg")
    turned = asset("#{AssetFixtures::FILES}/turned.jpg")
    assert_equal [600, 1200], turned.dimensions
    assert_equal [320, 640], turned.dimensions("normal")
    assert_equal [320, 640], opened(turned.blob_for("normal")).first(2)
  end

  test "a file is needed, and can't be over the limit" do
    none = RadiantClipped::Asset.new(title: "None")
    refute none.save
    assert_equal ["You must choose a file to upload!"], none.errors[:upload]
    settings("assets.max_asset_size" => "1")
    big = RadiantClipped::Asset.new(upload: upload(text_file("big.txt", "x" * 1_048_577)))
    refute big.save
    assert_match "up to 1 MB", big.errors[:upload].first
    assert asset(text_file("just.txt", "x" * 1_048_576))
  end

  test "thumbnails come out at the size the page is told" do
    photo = asset
    { "normal" => [640, 320], "small" => [320, 160], "icon" => [42, 42], "thumbnail" => [100, 100], "native" => [1200, 600] }.each do |style, size|
      assert_equal size, photo.dimensions(style), style
      assert_equal size, opened(photo.blob_for(style)).first(2), style
    end
    assert_equal %w[image/jpeg image/png image/jpeg], %w[normal icon native].map { photo.blob_for(_1).content_type }
    small = asset(picture("small.png", width: 200, height: 100))
    assert_equal [200, 100], opened(small.blob_for("normal")).first(2), "not enlarged"
    odd = asset(picture("odd.jpg", width: 1000, height: 334))
    assert_equal odd.dimensions("normal"), opened(odd.blob_for("normal")).first(2)
  end

  test "transparent parts are white in a JPEG" do
    path = "#{AssetFixtures::FILES}/clear.png"
    Vips::Image.black(50, 50, bands: 4).copy(interpretation: :srgb).cast(:uchar).write_to_file(path)
    assert_equal [255, 255, 255], opened(asset(path).blob_for("native")).last
  end

  test "the sizes are the site's, however they're written" do
    settings("assets.thumbnails.image" => "wide:geometry=300x|tiny:20x20#|web:size=640x640>,format=png")
    photo = asset
    assert_equal %w[icon native thumbnail tiny web wide], photo.styles.keys.sort
    assert_equal [[300, 150], [20, 20], "png"], [photo.dimensions("wide"), photo.dimensions("tiny"), photo.extension("web")]
    refute photo.has_style?("normal")
  end

  test "addresses are the old ones" do
    photo = asset
    assert_equal "/system/assets/#{photo.id}/original/photo.jpg", photo.thumbnail
    assert_equal "/system/assets/#{photo.id}/normal/photo_normal.jpg", photo.thumbnail("normal")
    assert_equal "/system/assets/#{photo.id}/icon/photo_icon.png", photo.thumbnail(:icon)
    photo.update_columns(asset_file_name: "old name.jpg")
    assert_equal "/system/assets/#{photo.id}/original/old%20name.jpg", photo.thumbnail
  end

  test "a file without a picture has its kind's icon" do
    notes = asset(text_file("notes.txt"))
    assert_match %r{radiant_clipped/document_thumbnail}, notes.thumbnail("thumbnail")
    assert_match %r{radiant_clipped/document_icon}, notes.thumbnail("normal")
    settings("assets.create_image_thumbnails?" => "false")
    assert_match %r{radiant_clipped/image_icon}, asset.thumbnail("icon")
    broken = asset(text_file("broken.xyz", "\x00\x01"))
    assert_match %r{radiant_clipped/unknown_thumbnail}, broken.thumbnail("thumbnail")
  end

  test "a PDF has a picture of its first page" do
    form = asset(pdf)
    assert form.pdf?
    skip "poppler isn't installed" unless form.has_style?("normal")
    assert_equal [320, 640], opened(form.blob_for("normal")).first(2)
    assert_equal [100, 100], opened(form.blob_for("thumbnail")).first(2)
    small = asset(pdf("small.pdf", width: 100, height: 200))
    assert_equal [100, 200], opened(small.blob_for("normal")).first(2), "not enlarged"
    form.regenerate!
    assert_equal [100, 100], opened(form.blob_for("thumbnail")).first(2)
  end

  test "searching and filtering" do
    kauri = asset(title: "Kauri 100%", caption: "In Northland")
    notes = asset(text_file("notes.txt"), title: "Notes")
    font = asset(text_file("face.woff", "wOFF"), title: "Face")
    found = ->(term) { RadiantClipped::Asset.matching(term).to_a }
    assert_equal [kauri], found.("KAURI")
    assert_equal [kauri], found.("northland")
    assert_equal [notes], found.("notes.t")
    assert_equal [kauri], found.("0%")
    assert_empty found.("%o%")
    of = ->(*types) { RadiantClipped::Asset.of_types(types).order(:id).to_a }
    assert_equal [[kauri], [notes], [font], [kauri, font], []],
                 [of.("image"), of.("document"), of.("font"), of.("image", "font"), of.("video")]
  end

  test "replacing the file keeps the asset, and changes its thumbnails" do
    photo = asset
    photo.blob_for("normal")
    photo.update!(upload: upload(picture("new.png", width: 300, height: 300)))
    photo = RadiantClipped::Asset.find(photo.id)
    assert_equal ["new.png", "image/png", [300, 300], "photo"], [photo.asset_file_name, photo.asset_content_type, photo.dimensions("normal"), photo.title]
    assert_equal [300, 300], opened(photo.blob_for("normal")).first(2)
  end

  test "where an asset is used: attached, by tag and by address" do
    photo = asset(title: "Kauri")
    other = asset(title: "Rimu")
    home = page
    attached = page("Attached", parent: home)
    attached.page_attachments.create!(asset: photo)
    by_id = page("By id", parent: home, body: %(<r:asset:image size="normal" id="#{photo.id}" />))
    by_name = page("By name", parent: home, body: %(<r:asset:link name="Kauri">x</r:asset:link>))
    by_address = page("By address", parent: home, body: %(<img src="#{photo.thumbnail("normal")}">))
    page("Other", parent: home, body: %(<r:asset:image id="#{photo.id}9" /> <img src="/system/assets/#{photo.id}9/original/x.jpg"> <r:asset:id id="#{other.id}" />))
    assert_equal [attached, by_address, by_id, by_name], photo.used_on.to_a
  end

  test "deleting an asset or page takes its attachments, and deletes the file" do
    photo = asset
    first = page
    first.page_attachments.create!(asset: photo)
    second = page("Second", parent: first).tap { _1.page_attachments.create!(asset: photo) }
    second.destroy
    assert_equal 1, RadiantClipped::PageAttachment.count
    key = photo.file.key
    perform_enqueued_jobs { photo.destroy }
    assert_equal 0, RadiantClipped::PageAttachment.count
    refute ActiveStorage::Blob.service.exist?(key)
  end

  test "attachments go last, in order" do
    home = page
    photos = Array.new(3) { asset(title: "Photo #{_1}") }
    photos.each { |photo| home.page_attachments.create!(asset: photo) }
    assert_equal [1, 2, 3], home.page_attachments.map(&:position)
    assert_equal photos, home.assets.to_a
  end
end
