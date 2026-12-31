module RadiantClipped
  module AssetsHelper
    # A small picture of an asset, or its kind's icon.
    def asset_thumbnail(asset) = image_tag(asset.thumbnail("thumbnail"), alt: "", loading: "lazy")

    # How big a file can be, and what happens to larger pictures.
    def upload_limit
      [t("clipped_extension.max_size", count: Settings.max_megabytes),
       (t("clipped_extension.larger_pictures") if Settings.on?("assets.shrink_large_pictures?"))].compact.join(" ")
    end

    # For an extension to add to: a note below an asset's title in the
    # lists; what goes with an asset on the page form, saved with the page;
    # a filter above the lists; and fields in the page form's upload popup.
    def asset_note(_asset) = nil
    def attachment_fields(_attachment) = nil
    def asset_filter = nil
    def upload_fields(_page) = nil

    # The new asset form on another screen, with the fields that extensions
    # add to it there: Radiant's regions are each screen's own.
    def with_new_asset_regions
      own, @region_set = @region_set, admin.asset.new
      yield
    ensure
      @region_set = own
    end

    # A page's attachments in order, with any that have been added, moved or
    # detached on its form and aren't saved yet.
    def page_form_attachments(page)
      attachments = page.page_attachments.to_a.each_with_index.sort_by { |each, i| [each.position || Float::INFINITY, i] }.map(&:first)
      ActiveRecord::Associations::Preloader.new(records: attachments, associations: { asset: { file_attachment: :blob } }).call
      attachments.select(&:asset)
    end

    # Whether Insert puts a Radius tag in a text box. When not, it's the HTML
    # there too. For an extension to say who can use tags.
    def insert_asset_tags? = true

    # The Insert button: the Radius tag for a text box, and the HTML for
    # CKEditor, which can't show the tag's picture. The HTML is escaped
    # again in the attribute (to_str), so a title in it stays text.
    def asset_insert_button(asset)
      kind = asset.asset_type.default_radius_tag
      size = Settings["assets.insertion_size"].presence
      size = nil unless size && asset.has_style?(size)
      radius = kind == "flash" ? %(<r:asset:flash id="#{asset.id}" />) : "<r:asset:#{kind}#{%( size="#{size}") if size && kind == "image"} id=\"#{asset.id}\" />"
      html = if kind == "image"
        width, height = asset.dimensions(size)
        tag.img(src: asset.thumbnail(size || "original"), alt: asset.title,
                **(width.positive? ? { width:, height: } : {}))
      else
        link_to(asset.title, asset.thumbnail)
      end
      button_tag t("clipped_extension.insert"), type: "button", class: "asset_action",
                                                data: { asset_action: "insert", radius: insert_asset_tags? ? radius : html.to_str, html: html.to_str }
    end
  end
end
