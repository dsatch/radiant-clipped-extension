require "rails/test_helper"

# What this adds to the page editor's "Add from the site" menu.
class EditorFormsTest < ActiveSupport::TestCase
  include AssetFixtures

  # Stands in for the CKEditor extension, which isn't loaded with its forms here.
  class Editor
    attr_reader :forms, :lists, :tags

    def initialize = (@forms, @lists, @tags = {}, {}, {})
    def form(name, **given) = @forms[name] = given
    def list(name, &block) = @lists[name] = block
    def tag(name, **given) = @tags[name] = given
  end

  def editor = @editor ||= Editor.new.tap { RadiantClipped::EditorForms.add(_1) }

  def assert_worded(name)
    words, fields = I18n.t("site_forms.#{name}"), editor.forms[name][:fields]
    assert words.values_at(:name, :about, :said).all?(String), name
    assert_equal fields.keys.sort, words[:fields].keys.sort
    fields.each { |key, field| assert_equal field[:options].keys.sort, words[:fields][key][:options].keys.sort, key if field[:options] }
  end

  test "the form for a page's files is worded, and its code shows them" do
    assert_worded "page_files"
    home = page
    [asset(picture("two.png", width: 100, height: 100), title: "Two"), asset(text_file("notes.txt"), title: "Notes")].each { home.page_attachments.create!(asset: _1) }
    fields = editor.forms["page_files"][:fields]
    show = ->(as, kind: "", order: "") { Page.find(home.id).send(:parse, fields[:as][:options][as].sub("%{kind}", kind).sub("%{order}", order)) }
    titles = ->(html) { html.scan(/Two|Notes/).uniq }
    assert_equal %w[Two Notes], titles.(show.(:list))
    assert_equal %w[Notes Two], titles.(show.(:list, order: fields[:order][:options][:title]))
    assert_empty titles.(show.(:list, kind: fields[:kind][:options][:pdf]))
    assert_equal 1, show.(:pictures).scan("<img").size
  end

  test "its tags are worded for the outline, and the site has them" do
    names = Page.new.tags.map(&:to_s)
    assert editor.tags.any?
    editor.tags.each do |name, given|
      assert names.any? { _1.match?(/\A#{name.gsub(/%\{\w+\}/, "[^:]+")}\z/) }, name
      words = I18n.t(given[:words] || "site_tags.#{name.tr(":", "_")}")
      assert words.is_a?(Hash) && words.values_at(:name, :said).all?(String), name
      assert words[:said_not], name if given[:opposite]
      assert_equal given.fetch(:fields, {}).keys.sort, words.fetch(:fields, {}).keys.sort, name
    end
  end
end
