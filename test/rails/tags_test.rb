require "rails/test_helper"

# From the old asset_tags_spec, with the tags it didn't cover.
class TagsTest < ActiveSupport::TestCase
  include AssetFixtures

  setup do
    @home = page
    @one = asset(picture("one.jpg", width: 400, height: 200), title: "One & only", caption: "First")
    @two = asset(picture("two.png", width: 100, height: 100), title: "Two")
    @notes = asset(text_file("notes.txt"), title: "Notes")
    [@one, @two].each { |a| @home.page_attachments.create!(asset: a) }
  end

  def render(text) = Page.find(@home.id).send(:parse, text)
  def assert_renders(expected, text) = assert_equal(expected, render(text), text)
  def assert_tag_error(message, text) = assert_match(message, assert_raises(RadiantClipped::AssetTags::TagError) { render(text) }.message)

  test "a page's assets" do
    assert_renders "#{@one.id},#{@two.id},", "<r:assets:each><r:asset:id />,</r:assets:each>"
    assert_renders "Two,One & only,", %(<r:assets:each by="position" order="desc"><r:asset:title />,</r:assets:each>)
    assert_renders "Two", %(<r:assets:each by="title" order="desc" limit="1"><r:asset:title /></r:assets:each>)
    assert_renders "Two", %(<r:assets:each limit="5" offset="1"><r:asset:title /></r:assets:each>)
    assert_renders "Two", %(<r:assets:each extensions="png|gif"><r:asset:title /></r:assets:each>)
    assert_renders "One & only Two", "<r:assets:first><r:asset:title /></r:assets:first> <r:assets:last><r:asset:title /></r:assets:last>"
    assert_renders "", %(<r:assets:each extensions="pdf">x</r:assets:each>)
  end

  test "assets:each only orders by an asset's columns" do
    assert_tag_error "can't order by", %(<r:assets:each by="(select password from users)">x</r:assets:each>)
    assert_tag_error "order must be", %(<r:assets:each order="asc; drop table assets">x</r:assets:each>)
    assert_renders "One & onlyTwo", %(<r:assets:each by="page_attachments.position"><r:asset:title /></r:assets:each>)
  end

  test "assets in pages" do
    assert_match(/\AOne.*pagination/m, render(%(<r:assets:each paginated="true" per_page="1"><r:asset:title /></r:assets:each>)))
  end

  test "if_assets and unless_assets" do
    assert_renders "yes", %(<r:if_assets min_count="2">yes</r:if_assets><r:unless_assets min_count="2">no</r:unless_assets>)
    assert_renders "no", %(<r:if_assets min_count="3">yes</r:if_assets><r:unless_assets min_count="3">no</r:unless_assets>)
    assert_renders "no", %(<r:if_assets min_count="2" extensions="png">yes</r:if_assets><r:unless_assets extensions="pdf">no</r:unless_assets>)
  end

  test "an asset by id or name, on its own or around other tags" do
    assert_renders "Notes notes.txt", %(<r:asset:name id="#{@notes.id}" /> <r:asset:filename name="Notes" />)
    assert_renders "Notes txt 5 text/plain", %(<r:asset name="Notes"><r:title /> <r:extension /> <r:asset_file_size /> <r:asset_content_type /></r:asset>)
    assert_renders "First Home /", %(<r:asset id="#{@one.id}"><r:caption /> <r:asset:page:title /> <r:asset:page:url /></r:asset>)
    assert_tag_error "Asset not found", %(<r:asset:url id="0" />)
    assert_tag_error "Asset not found", "<r:asset:url />"
  end

  test "url, image and link" do
    base = "/system/assets/#{@one.id}"
    assert_renders "#{base}/original/one.jpg", %(<r:asset:url id="#{@one.id}" />)
    assert_renders "#{base}/icon/one_icon.png", %(<r:asset:url size="icon" id="#{@one.id}" />)
    assert_renders "#{base}/thumbnail/one_thumbnail.png", %(<r:asset:thumbnail id="#{@one.id}" />)
    assert_renders %(<img alt="One &amp; only" src="#{base}/original/one.jpg" />), %(<r:asset:image id="#{@one.id}" />)
    assert_renders %(<img alt="A &quot;tree&quot;" class="left" src="#{base}/small/one_small.jpg" />),
                   %(<r:asset:image id="#{@one.id}" size="small" class="left" alt='A "tree"' />)
    assert_renders %(<a href="#{base}/original/one.jpg">One & only</a>), %(<r:asset:link id="#{@one.id}" />)
    assert_renders %(<a href="#{base}/icon/one_icon.png#top" class="b">Here</a>), %(<r:asset:link id="#{@one.id}" size="icon" anchor="top" class="b" text="Here" />)
    assert_renders %(<a href="#{base}/original/one.jpg"><b>Go</b></a>), %(<r:asset:link id="#{@one.id}"><b>Go</b></r:asset:link>)
    assert_tag_error "has no 'huge' thumbnail", %(<r:asset:image id="#{@one.id}" size="huge" />)
  end

  test "sizes and shape" do
    { "width" => "400", "height" => "200", "orientation" => "horizontal", "aspect" => "2.0" }.each { |t, v| assert_renders v, %(<r:asset:#{t} id="#{@one.id}" />) }
    { "width" => "42", "height" => "42", "orientation" => "square", "aspect" => "1.0" }.each { |t, v| assert_renders v, %(<r:asset:#{t} id="#{@one.id}" size="icon" />) }
    assert_renders "229", %(<r:asset:top_padding id="#{@one.id}" container="500" />)
    assert_renders "200", %(<r:asset:top_padding id="#{@one.id}" container="500" size="thumbnail" />)
    assert_tag_error "'container' attribute required", %(<r:asset:top_padding id="#{@one.id}" />)
    assert_tag_error "Can't determine width", %(<r:asset:width id="#{@notes.id}" />)
  end

  test "by kind of file" do
    assert_renders "a", %(<r:asset:if_image name="Two">a</r:asset:if_image><r:asset:if_video name="Two">b</r:asset:if_video>)
    assert_renders "d", %(<r:asset:unless_image name="Two">c</r:asset:unless_image><r:asset:unless_pdf name="Two">d</r:asset:unless_pdf>)
    assert_renders "png", %(<r:assets:each><r:asset:if_content_type matches="PNG$">png</r:asset:if_content_type></r:assets:each>)
  end

  test "Flash shows its fallback" do
    movie = asset(text_file("movie.swf", "FWS"), title: "Movie")
    assert_renders %(<object type="application/x-shockwave-flash" data="#{movie.thumbnail}" width="9" height="8">Sorry</object>),
                   %(<r:asset:flash name="Movie" width="9" height="8">Sorry</r:asset:flash>)
    assert_renders "", %(<r:asset:flash name="Two">Sorry</r:asset:flash>)
  end

  test "the old plural tags still work" do
    assert_renders "#{@one.thumbnail} One & only", "<r:assets:first><r:assets:url /> <r:asset:name /></r:assets:first>"
    assert_renders "One", %(<r:assets:first><r:assets:if_content_type matches="jpeg">One</r:assets:if_content_type></r:assets:first>)
  end
end
