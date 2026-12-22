require "rails/test_helper"

class FilesTest < ActionDispatch::IntegrationTest
  include AssetFixtures

  test "the file and its sizes are at their addresses, for anyone" do
    path = picture
    photo = asset(path)
    get photo.thumbnail
    assert_response :success
    assert_equal ["image/jpeg", File.binread(path)], [response.media_type, response.body.b]
    assert_match(/\Ainline/, response.headers["Content-Disposition"])
    assert_match "public", response.headers["Cache-Control"]
    get photo.thumbnail("thumbnail")
    assert_equal ["image/png", 100], [response.media_type, Vips::Image.new_from_buffer(response.body, "").width]
  end

  test "an unchanged file isn't sent again, and a replaced one is" do
    photo = asset
    get photo.thumbnail
    etag = response.headers["ETag"]
    get photo.thumbnail, headers: { "If-None-Match" => etag }
    assert_response :not_modified
    photo.update!(upload: upload(picture("photo.jpg", width: 10, height: 10)))
    get photo.thumbnail, headers: { "If-None-Match" => etag }
    assert_response :success
  end

  test "part of a file, as video players ask" do
    clip = asset(text_file("notes.txt", "0123456789"))
    get clip.thumbnail, headers: { "Range" => "bytes=2-4" }
    assert_response :partial_content
    assert_equal ["234", "bytes 2-4/10"], [response.body, response.headers["Content-Range"]]
    get clip.thumbnail, headers: { "Range" => "bytes=20-" }
    assert_response :range_not_satisfiable
    get clip.thumbnail, headers: { "Range" => "bytes=0-1,4-5" }
    assert_equal [200, "0123456789"], [response.status, response.body]
  end

  test "a file that could carry a script is downloaded" do
    { "page.html" => "<html><script>alert(1)</script></html>", "drawing.svg" => %(<svg xmlns="http://www.w3.org/2000/svg"><script/></svg>) }.each do |name, content|
      get asset(text_file(name, content)).thumbnail
      assert_match(/\Aattachment/, response.headers["Content-Disposition"], name)
      assert_equal "application/octet-stream", response.media_type, name
    end
    get asset(text_file("notes.txt")).thumbnail
    assert_match(/\Ainline/, response.headers["Content-Disposition"])
  end

  test "a thumbnail waits for a busy database, then gives up" do
    photo = asset
    refusals = 2
    original = RadiantClipped::Asset.instance_method(:blob_for)
    RadiantClipped::Asset.define_method(:blob_for) do |style|
      raise ActiveRecord::StatementTimeout, "database is locked" if (refusals -= 1) >= 0

      original.bind_call(self, style)
    end
    RadiantClipped::FilesController.define_method(:sleep) { |_| nil }
    get photo.thumbnail("icon")
    assert_response :success
    refusals = 100
    get photo.thumbnail("small")
    assert_response :internal_server_error
  ensure
    RadiantClipped::Asset.define_method(:blob_for, original)
    RadiantClipped::FilesController.remove_method(:sleep)
  end

  test "wrong addresses and pictures that can't be made aren't found" do
    photo = asset
    ["/system/assets/#{photo.id}/original/other.jpg", "/system/assets/#{photo.id}/huge/photo_huge.jpg", "/system/assets/#{photo.id + 1}/original/photo.jpg"].each do |address|
      get address
      assert_response :not_found, address
    end
    broken = asset(text_file("broken.jpg", File.binread(picture)[0, 200]))
    get "/system/assets/#{broken.id}/normal/broken_normal.jpg"
    assert_response :not_found
  end

  test "a file an extension has limited isn't served here" do
    photo = asset
    RadiantClipped::Asset.define_method(:public_file?) { false }
    get photo.thumbnail
    assert_response :forbidden
    assert_empty response.body
  ensure
    RadiantClipped::Asset.define_method(:public_file?) { true }
  end
end
