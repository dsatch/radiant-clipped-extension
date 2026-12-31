require "rails/test_helper"

class AdminTest < ActionDispatch::IntegrationTest
  include AssetFixtures

  # Errors raise in the tests, rather than giving an error page.
  setup do
    @show_exceptions = Rails.application.env_config["action_dispatch.show_exceptions"]
    Rails.application.env_config["action_dispatch.show_exceptions"] = :none
  end
  teardown { Rails.application.env_config["action_dispatch.show_exceptions"] = @show_exceptions }

  AJAX = { "X-Requested-With" => "XMLHttpRequest" }.freeze

  setup do
    @admin = user("admin", admin: true)
    @editor = user("editor")
    @home = page
  end

  def titles = css_select(".asset .title").map { _1.text.strip }

  test "every page needs a login" do
    photo = asset
    ["/admin/assets", "/admin/assets/new", "/admin/assets/#{photo.id}/edit", "/admin/assets/#{photo.id}/remove", "/admin/page_attachments/new?asset_id=#{photo.id}"].each do |path|
      get path
      assert_redirected_to "/admin/login", path
    end
    post "/admin/assets", params: { asset: { files: [upload(picture)] } }
    delete "/admin/assets/#{photo.id}"
    assert_equal [photo], RadiantClipped::Asset.all.to_a
  end

  test "the Assets tab lists, searches and filters, newest first" do
    asset(title: "Kauri")
    travel(1.minute) { asset(text_file("notes.txt"), title: "Notes") }
    sign_in @editor
    get "/admin/assets"
    assert_response :success
    assert_select "#navigation a[href='/admin/assets']", "Assets"
    assert_equal %w[Notes Kauri], titles
    assert_select ".asset_filters input", 7
    get "/admin/assets", params: { search: "kau" }
    assert_equal %w[Kauri], titles
    get "/admin/assets", params: { filter: %w[document nonsense] }
    assert_equal %w[Notes], titles
    assert_select ".asset_filters input[checked]", 1
    get "/admin/assets", params: { search: "zzz" }
    assert_select "p.none"
  end

  test "the list on its own, for the search as you type and the page form" do
    photo = asset(title: "Kauri")
    sign_in @editor
    get "/admin/assets", headers: AJAX
    assert_select "#navigation", 0
    assert_select "a[href='/admin/assets/#{photo.id}/edit']"
    get "/admin/assets", params: { picking: 1 }, headers: AJAX
    assert_select "a[href='/admin/assets/#{photo.id}/edit']", 0
    assert_select "button[data-asset-action=attach][data-url='/admin/page_attachments/new?asset_id=#{photo.id}']"
    insert = css_select("button[data-asset-action=insert]").first
    assert_equal %(<r:asset:image size="normal" id="#{photo.id}" />), insert["data-radius"]
    assert_equal %(<img src="#{photo.thumbnail("normal")}" alt="Kauri" width="640" height="320">), insert["data-html"]
  end

  test "the popup's page links keep the search" do
    3.times { asset(title: "Kauri #{_1}") }
    sign_in @editor
    get "/admin/assets", params: { picking: 1, pp: 2, search: "kauri" }, headers: AJAX
    assert_equal 2, titles.size
    assert_match %r{\A/admin/assets\?.*search=kauri}, css_select(".pagination a").first["href"]
  end

  test "what's inserted for other files is a link, with the title made safe" do
    notes = asset(text_file("notes.txt"), title: %(<b>"Notes"</b>))
    sign_in @editor
    get "/admin/assets", params: { picking: 1 }, headers: AJAX
    insert = css_select("button[data-asset-action=insert]").first
    assert_equal %(<r:asset:link id="#{notes.id}" />), insert["data-radius"]
    assert_equal %(<a href="#{notes.thumbnail}">&lt;b&gt;&quot;Notes&quot;&lt;/b&gt;</a>), insert["data-html"]
  end

  test "uploading several files" do
    sign_in @editor
    get "/admin/assets/new"
    assert_select "form#new_asset[enctype='multipart/form-data'] input[type=file][multiple]"
    assert_select "#new_asset input[type=submit][value='Create Asset']"
    post "/admin/assets", params: { asset: { title: "", caption: "Trees", files: [upload(picture("a.jpg")), upload(picture("b.jpg"))] } }
    assert_redirected_to "/admin/assets"
    assert_equal [%w[a Trees], %w[b Trees]], RadiantClipped::Asset.order(:id).pluck(:title, :caption)
    assert_equal [@editor.id], RadiantClipped::Asset.distinct.pluck(:created_by_id)
    post "/admin/assets", params: { continue: "1", asset: { title: "C", files: [upload(picture("c.jpg"))] } }
    assert_redirected_to "/admin/assets/#{RadiantClipped::Asset.maximum(:id)}/edit"
  end

  # Dropping needs a browser: this is what its script counts on.
  test "files can be dropped on the Assets tab and a page's assets" do
    sign_in @editor
    get "/admin/assets"
    assert_select "[data-controller~=file-drop][data-controller~=popup][data-file-drop-anywhere-value=true][data-file-drop-input-value=asset_files]" do
      assert_select "#upload_asset[data-popup-target=dialog][style='display: none'] form[action='/admin/assets'][enctype='multipart/form-data']" do
        assert_select "input#asset_files[type=file][multiple][name='asset[files][]']", 1
        assert_select "input[name='asset[title]']", 1
        assert_select "button[type=submit]", "Upload"
      end
    end
    get "/admin/assets", headers: AJAX
    assert_select "#upload_asset", 0
    fields = Radiant::AdminUI.instance.asset.new[:extended_metadata]
    begin
      fields << "limits"
      get "/admin/assets"
      assert_select "#upload_asset form", /limits/, "fields extensions add to the new asset form"
    ensure
      fields.delete("limits")
    end
    get "/admin/pages/#{@home.id}/edit"
    assert_select "#attachment_list[data-controller~=file-drop][data-file-drop-input-value=upload_asset_files]:not([data-file-drop-anywhere-value])"
    assert_select "#upload_asset input#upload_asset_files[type=file][multiple]", 1
    assert_select "script[type=importmap]", /file_drop_controller/
  end

  test "an upload that can't be kept says why" do
    settings("assets.max_asset_size" => "1")
    sign_in @editor
    post "/admin/assets", params: { asset: { title: "" } }
    assert_response :unprocessable_entity
    assert_select "#error", /must choose a file/
    post "/admin/assets", params: { asset: { files: [upload(picture("ok.jpg")), upload(text_file("big.txt", "x" * 1_100_000))] } }
    assert_response :unprocessable_entity
    assert_select "#error", /big.txt: is too big/
    assert_select "#notice", /ok.jpg/
    assert_equal ["ok.jpg"], RadiantClipped::Asset.pluck(:asset_file_name)
  end

  test "editing, replacing the file, and where it's used" do
    photo = asset(title: "Kauri")
    @home.page_attachments.create!(asset: photo)
    sign_in @editor
    get "/admin/assets/#{photo.id}/edit"
    assert_select "img.preview[src='#{photo.thumbnail("normal")}']"
    assert_select ".used_on a[href='/admin/pages/#{@home.id}/edit']", "Home"
    put "/admin/assets/#{photo.id}", params: { asset: { title: "Rimu", caption: "Tall" } }
    assert_redirected_to "/admin/assets"
    assert_equal %w[Rimu Tall photo.jpg], photo.reload.values_at(:title, :caption, :asset_file_name)
    put "/admin/assets/#{photo.id}", params: { asset: { title: "Rimu", upload: upload(picture("new.png")) } }
    assert_equal "new.png", photo.reload.asset_file_name
    assert_equal @editor.id, photo.updated_by_id
    settings("assets.max_asset_size" => "1")
    put "/admin/assets/#{photo.id}", params: { asset: { upload: upload(text_file("big.txt", "x" * 1_100_000)) } }
    assert_response :unprocessable_entity
    assert_equal "new.png", photo.reload.asset_file_name
  end

  test "removing asks first, and says where it's used" do
    photo = asset(title: "Kauri")
    page("News", parent: @home, body: %(<r:asset:image id="#{photo.id}" />))
    sign_in @editor
    get "/admin/assets/#{photo.id}/remove"
    assert_select ".used_on a", "News"
    assert_select "form#remove_asset"
    delete "/admin/assets/#{photo.id}"
    assert_redirected_to "/admin/assets"
    assert_equal 0, RadiantClipped::Asset.count
  end

  test "making thumbnails again: one by designers, all by administrators" do
    photo = asset
    photo.blob_for("normal")
    made = -> { ActiveStorage::VariantRecord.count }
    sign_in @editor
    get "/admin/assets/#{photo.id}/edit"
    assert_select "form[action$='/refresh']", 0
    post "/admin/assets/regenerate"
    assert_redirected_to "/admin/assets"
    assert_match "admin privileges", flash[:error]
    sign_in user("designer", designer: true)
    get "/admin/assets/#{photo.id}/edit"
    assert_select "form[action$='/refresh']"
    post "/admin/assets/regenerate"
    get "/admin/assets/refresh"
    assert_redirected_to "/admin/assets"
    assert_equal 1, made.call
    sign_in @admin
    get "/admin/assets/#{photo.id}/edit"
    assert_select "form[action$='/refresh']"
    put "/admin/assets/#{photo.id}/refresh"
    assert_equal 0, made.call
    photo.reload.blob_for("normal")
    get "/admin/assets/refresh"
    assert_select "form#regenerate_assets"
    post "/admin/assets/regenerate"
    assert_equal 0, made.call
  end

  test "the page form shows and saves the page's assets" do
    one, two, three = %w[One Two Three].map { asset(title: _1) }
    [one, two].each { |a| @home.page_attachments.create!(asset: a) }
    sign_in @editor
    get "/admin/pages/#{@home.id}/edit"
    assert_equal %w[One Two], css_select("#attachment_fields .title").map { _1.text.strip }
    assert_select "#attach_asset .asset_search"
    assert_select "#upload_asset form[action='/admin/assets']"
    first, second = @home.page_attachments.to_a
    # A page that can't be saved comes back as its form was left.
    put "/admin/pages/#{@home.id}", params: { page: { title: "", page_attachments_attributes: {
      one.uuid => { id: first.id, asset_id: one.id, position: "2", _destroy: "1" },
      two.uuid => { id: second.id, asset_id: two.id, position: "1", _destroy: "" },
      "new" => { asset_id: (three = asset(title: "Three")).id, position: "2" }
    } } }
    assert_response :unprocessable_entity
    assert_equal [two, one, three].map { _1.id.to_s }.sort, css_select("#attachment_fields li").map { _1["data-attachment"] }.sort
    assert_equal two.id.to_s, css_select("#attachment_fields li").first["data-attachment"]
    assert_select "li[hidden][data-attachment='#{one.id}'] input[name$='[_destroy]'][value='1']"
    assert_select "li.unsaved[data-attachment='#{three.id}']"
    assert_equal [one, two], @home.reload.assets.to_a

    put "/admin/pages/#{@home.id}", params: { page: { title: "Home", page_attachments_attributes: {
      one.uuid => { id: first.id, asset_id: one.id, position: "1", _destroy: "1" },
      two.uuid => { id: second.id, asset_id: two.id, position: "2", _destroy: "" },
      three.uuid => { asset_id: three.id, position: "1" }
    } } }
    assert_redirected_to "/admin/pages"
    assert_equal [three, two], @home.reload.assets.to_a
  end

  test "a new page is saved with its assets" do
    photo = asset
    sign_in @editor
    get "/admin/pages/#{@home.id}/children/new"
    assert_select "#attachment_list"
    post "/admin/pages", params: { page: { title: "News", slug: "news", breadcrumb: "News", parent_id: @home.id, status_id: 100,
                                           page_attachments_attributes: { photo.uuid => { asset_id: photo.id, position: "1" } } } }
    assert_equal [photo], Page.find_by!(slug: "news").assets.to_a
  end

  test "the page form can't put an asset on another page" do
    photo = asset
    other = page("Other", parent: @home)
    sign_in @editor
    put "/admin/pages/#{@home.id}", params: { page: { page_attachments_attributes: { "0" => { asset_id: photo.id, page_id: other.id } } } }
    assert_empty other.assets
    assert_equal [photo], @home.assets.to_a
    put "/admin/pages/#{@home.id}", params: { page: { page_attachments_attributes: { "0" => { id: @home.page_attachments.first.id, page_id: other.id } } } }
    assert_empty other.reload.assets
    assert_equal [photo], @home.reload.assets.to_a
  end

  test "whoever uploads a picture that's made smaller is told" do
    settings("assets.max_asset_size" => "1")
    noise = Vips::Image.gaussnoise(1600, 1200, mean: 128, sigma: 60).cast(:uchar)
    noise.write_to_file("#{AssetFixtures::FILES}/noise.jpg", Q: 95)
    noise = -> { upload("#{AssetFixtures::FILES}/noise.jpg") }
    sign_in @editor
    get "/admin/assets/new"
    assert_select ".desc", /Up to 1 MB\. Larger pictures are made smaller\./
    said = /Made smaller to fit the limit: noise\.jpg \([\d.]+ MB to [\d.]+ KB\)\./
    post "/admin/assets", params: { asset: { files: [noise.call, upload(picture("ok.jpg"))] } }
    assert_match said, flash[:notice]
    post "/admin/assets", params: { asset: { files: [noise.call, upload(text_file("big.txt", "x" * 1_100_000))] } }
    assert_select "#notice", said
    post "/admin/assets", params: { for_attachment: 1, asset: { files: [noise.call] } }, headers: AJAX
    assert_response :success
    assert_match said, CGI.unescape(response.headers["X-Asset-Notes"])
    photo = asset(picture("small.jpg"))
    put "/admin/assets/#{photo.id}", params: { asset: { upload: noise.call } }
    assert_match said, flash[:notice]
    put "/admin/assets/#{photo.id}", params: { asset: { title: "Same" } }
    assert_no_match said, flash[:notice].to_s
    settings("assets.shrink_large_pictures?" => "false")
    get "/admin/assets/new"
    assert_select ".desc", "Up to 1 MB."
  end

  test "choosing and uploading from the page form gives the list's items" do
    photo = asset(title: "Kauri")
    sign_in @editor
    get "/admin/page_attachments/new", params: { asset_id: photo.id }
    assert_select "li.asset.unsaved input[name='page[page_attachments_attributes][#{photo.uuid}][asset_id]'][value='#{photo.id}']"
    assert_select "input[name$='[_destroy]']", 0
    get "/admin/page_attachments/new", params: { asset_id: 0 }
    assert_response :not_found
    settings("assets.max_asset_size" => "1")
    big = -> { upload(text_file("big.txt", "x" * 1_100_000)) }
    post "/admin/assets", params: { for_attachment: 1, asset: { files: [upload(picture("a.jpg")), big.call] } }, headers: AJAX
    assert_response :success
    assert_select "li.asset", 1
    assert_match "big.txt", CGI.unescape(response.headers["X-Asset-Errors"])
    post "/admin/assets", params: { for_attachment: 1, asset: { files: [big.call] } }, headers: AJAX
    assert_response :unprocessable_entity
    assert_match "big.txt: is too big", response.body
  end

  test "CKEditor finds assets on the page form" do
    sign_in @editor
    get "/admin/pages/#{@home.id}/edit"
    assert_select "[data-editor-files][data-controller~=page-assets]:not([data-page-assets-absolute-value])", 1
    assert_select "#attach_asset:not(.not_attaching)", 1
    # What a picture dropped in the text sends: no title, nothing else.
    post "/admin/assets", params: { for_attachment: 1, asset: { files: [upload(picture("dropped.jpg"))] } }, headers: AJAX
    assert_response :success
    assert_match(/\A<img src="[^"]+" alt="dropped"/, css_select("[data-asset-action=insert]").first["data-html"])
    assert_empty @home.reload.assets
  end

  # The reader extension isn't loaded in these tests, so a stand-in is.
  test "CKEditor finds assets on the message form, when the reader extension is there" do
    message = RadiantClipped::Engine::MESSAGE_REGIONS.first
    admin = Radiant::AdminUI.new
    RadiantClipped::Engine.add_admin_regions(admin)
    refute admin.respond_to?(:message) && admin.message, "without the reader extension"
    regions = Module.new do
      def self.install(admin)
        admin.define_singleton_method(:message) { @message ||= OpenStruct.new(edit: Radiant::AdminUI::RegionSet.new) }
      end
    end
    Object.const_set(:RadiantReader, Module.new).const_set(:Regions, regions)
    begin
      2.times { RadiantClipped::Engine.add_admin_regions(admin) }
      assert_equal [message[3]], admin.message.edit[:main]
    ensure
      Object.send(:remove_const, :RadiantReader)
    end
  end

  test "the message form's popups have no attaching, and give the site's address" do
    main = Radiant::AdminUI.instance.page.edit[:form]
    main << "radiant_clipped/admin/messages/assets"
    sign_in @editor
    get "/admin/pages/#{@home.id}/edit"
    assert_select "#content [data-editor-files][data-page-assets-absolute-value=true]", 1
    assert_select "#content #attach_asset", 0, "outside the form"
    assert_select "#attach_asset.not_attaching", 1
  ensure
    main&.delete("radiant_clipped/admin/messages/assets")
  end

  test "the settings are on the settings page, with their defaults" do
    sign_in @admin
    get "/admin/configuration"
    assert_select "h4", "Assets"
    get "/admin/configuration/edit"
    assert_select "#asset_settings input[value='5']"
    assert_equal "normal:size=640x640>|small:size=320x320>", RadiantClipped::ConfigRow.find_by(key: "assets.thumbnails.image").value
  end

  test "the pages in the other languages have no missing texts" do
    photo = asset
    %w[de fr nl ru].each do |locale|
      next unless I18n.available_locales.include?(locale.to_sym)

      @admin.update!(locale:)
      sign_in @admin
      ["/admin/assets", "/admin/assets/new", "/admin/assets/refresh", "/admin/assets/#{photo.id}/edit", "/admin/assets/#{photo.id}/remove", "/admin/pages/#{@home.id}/edit"].each do |path|
        get path
        assert_response :success
        refute_match(/translation[ _]missing|%\{|&amp;\w+;/i, response.body, "#{locale} #{path}")
      end
    end
  end
end
