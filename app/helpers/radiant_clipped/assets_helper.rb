module RadiantClipped
  module AssetsHelper
    # A small picture of an asset, or its kind's icon.
    def asset_thumbnail(asset) = image_tag(asset.thumbnail("thumbnail"), alt: "", loading: "lazy")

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
                                                data: { asset_action: "insert", radius:, html: html.to_str }
    end
  end
end
