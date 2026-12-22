module RadiantClipped
  # The r:asset and r:assets tags, on every page.
  module AssetTags
    include ::Radiant::Taggable

    class TagError < StandardError; end

    %w[top_padding width height caption asset_file_name asset_content_type asset_file_size id filename image flash
       thumbnail url link extension if_content_type page:title page:url].each do |name|
      deprecated_tag "assets:#{name}", substitute: "asset:#{name}", deadline: "2.0"
    end

    desc %{
      The namespace for referencing images and assets.

      *Usage:*
      <pre><code><r:asset [name="asset name" or id="asset id"]>...</r:asset></code></pre>
    }
    tag "asset" do |tag|
      find_asset(tag, tag.attr.dup) unless tag.attr.empty?
      tag.expand
    end

    desc %{
      Cycles through all assets attached to the current page.
      This tag does not require the name atttribute, nor do any of its children.
      Use the @limit@ and @offset@ attribute to render a specific number of assets.
      Use @by@ and @order@ attributes to control the order of assets.
      Use @extensions@ attribute to specify which assets to be rendered.

      *Usage:*
      <pre><code><r:assets:each [limit=0] [offset=0] [order="asc|desc"] [by="position|title|..."] [extensions="png|pdf|doc"]>...</r:assets:each></code></pre>
    }
    tag("assets") { |tag| tag.expand }
    tag "assets:each" do |tag|
      tag.locals.assets = page_assets(tag)
      tag.render("asset_list", tag.attr.dup, &tag.block)
    end

    # A list of assets, in pages with paginated="true". tag.locals.assets
    # must be set, but can be empty.
    tag "asset_list" do |tag|
      raise TagError, "r:asset_list: no assets to list" unless tag.locals.assets

      paging = pagination_find_options(tag)
      assets = paging ? tag.locals.assets.paginate(paging) : tag.locals.assets.to_a
      result = assets.map do |asset|
        tag.locals.asset = asset
        tag.expand
      end
      if paging && assets.total_pages > 1
        tag.locals.paginated_list = assets
        result << tag.render("pagination", tag.attr.dup)
      end
      result.join
    end

    desc %{
      References the first asset attached to the current page.

      *Usage:*
      <pre><code><r:assets:first>...</r:assets:first></code></pre>
    }
    tag "assets:first" do |tag|
      tag.expand if (tag.locals.asset = tag.locals.page.assets.first)
    end

    desc %{
      References the last asset attached to the current page.

      *Usage:*
      <pre><code><r:assets:last>...</r:assets:last></code></pre>
    }
    tag "assets:last" do |tag|
      tag.expand if (tag.locals.asset = tag.locals.page.assets.last)
    end

    desc %{
      Renders the contained elements only if the current contextual page has one or
      more assets. The @min_count@ attribute specifies the minimum number of required
      assets. You can also filter by extensions with the @extensions@ attribute.

      *Usage:*
      <pre><code><r:if_assets [min_count="n"]>...</r:if_assets></code></pre>
    }
    tag("if_assets") { |tag| tag.expand if enough_assets?(tag) }

    desc %{
      The opposite of @<r:if_assets/>@.
    }
    tag("unless_assets") { |tag| tag.expand unless enough_assets?(tag) }

    # The page's own title and address, inside an asset tag.
    tag("asset:page") { |tag| tag.expand }
    tag("asset:page:title") { |tag| tag.locals.page.title }
    tag("asset:page:url") { |tag| tag.locals.page.url }

    desc %{
      Renders the value for a top padding for a thumbnail. Put the thumbnail in a
      container with specified height and using this tag you can vertically
      align the image within its container.

      *Usage*:
      <pre><code><r:asset:top_padding container = "140" [size="icon"]/></code></pre>

      *Working Example*:
      <pre><code>
        <ul>
          <r:assets:each>
            <li style="height:140px">
              <img style="padding-top:<r:asset:top_padding size='category' container='140' />px"
                   src="<r:asset:url />" alt="<r:asset:title />" />
            </li>
          </r:assets:each>
        </ul>
      </code></pre>
    }
    tag "asset:top_padding" do |tag|
      asset, options = asset_and_options(tag)
      raise TagError, "'container' attribute required" unless options["container"]

      size = sized(asset, options, "icon")
      ((options["container"].to_i - asset.height(size)) / 2).to_s
    end

    %w[height width].each do |dimension|
      desc %{
        Renders the #{dimension} of the asset.
      }
      tag "asset:#{dimension}" do |tag|
        asset, options = asset_and_options(tag)
        unless asset.dimensions_known?
          raise TagError, "Can't determine #{dimension} for this Asset. It may not be a supported type."
        end

        asset.public_send(dimension, sized(asset, options)).to_s
      end
    end

    desc %{
      Returns a string representing the orientation of the asset, which must be imageable.
      (ie, it is an image or it has been processed to produce an image).
      Can be 'horizontal', 'vertical' or 'square'.
    }
    tag "asset:orientation" do |tag|
      asset, options = asset_and_options(tag)
      asset.orientation(sized(asset, options))
    end

    desc %{
      Returns the aspect ratio of the asset, which must be an image.
    }
    tag "asset:aspect" do |tag|
      asset, options = asset_and_options(tag)
      asset.aspect(sized(asset, options)).to_s
    end

    desc %{
      Renders the containing elements only if the asset's content type matches
      the regular expression given in the @matches@ attribute. If the
      @ignore_case@ attribute is set to false, the match is case sensitive. By
      default, @ignore_case@ is set to true.

      The @name@ or @id@ attribute is required on the parent tag unless this tag is used in @assets:each@.

      *Usage:*
      <pre><code><r:assets:each><r:asset:if_content_type matches="regexp" [ignore_case=true|false"]>...</r:asset:if_content_type></r:assets:each></code></pre>
    }
    tag "asset:if_content_type" do |tag|
      regexp = build_regexp_for(tag, tag.attr.dup)
      asset, = asset_and_options(tag)
      tag.expand if asset.asset_content_type.to_s.match?(regexp)
    end

    # Such as asset:if_image and asset:unless_video.
    AssetType.all.each do |type|
      tag("asset:if_#{type.name}") { |tag| tag.expand if asset_and_options(tag).first.public_send(:"#{type.name}?") }
      tag("asset:unless_#{type.name}") { |tag| tag.expand unless asset_and_options(tag).first.public_send(:"#{type.name}?") }
    end

    %i[title caption asset_file_name extension asset_content_type asset_file_size id].each do |method|
      desc %{
        Renders the @#{method}@ attribute of the asset
      }
      tag("asset:#{method}") { |tag| asset_and_options(tag).first.public_send(method).to_s }
    end

    tag("asset:name") { |tag| tag.render("asset:title", tag.attr.dup) }
    tag("asset:filename") { |tag| asset_and_options(tag).first.asset_file_name.to_s }

    desc %{
      Renders an image tag for the asset.

      Using the optional @size@ attribute, different sizes can be display.
      "thumbnail" and "icon" sizes are built in, but custom ones can be set
      by changing @assets.thumbnails.[type]@ in the Radiant::Config settings.

      *Usage:*
      <pre><code><r:asset:image [name="asset name" or id="asset id"] [size="icon|thumbnail|whatever"]></code></pre>
    }
    tag "asset:image" do |tag|
      asset, options = asset_and_options(tag)
      size = sized(asset, options)
      options.delete("size")
      options["alt"] ||= asset.title
      "<img#{html_attributes(options.merge("src" => asset.thumbnail(size)).sort)} />"
    end

    desc %{
      Embeds a flash-movie in a cross-browser-compatible fashion using only HTML
      If no width and height attributes are given it will use the intrinsic
      dimensions of the swf file. Browsers no longer play Flash, so visitors see
      the fallback content.

      *Usage:*
      <pre><code><r:asset:flash [name="asset name" or id="asset id"] [width="100"] [height="100"]>Fallback content</flash></code></pre>
    }
    tag "asset:flash" do |tag|
      asset, = asset_and_options(tag)
      if asset.flash?
        size = { "width" => tag.attr["width"] || asset.width, "height" => tag.attr["height"] || asset.height }
        attributes = { "type" => "application/x-shockwave-flash", "data" => asset.thumbnail }.merge(size)
        "<object#{html_attributes(attributes)}>#{tag.expand}</object>"
      end
    end

    desc %{
      Renders the url for the asset. If the asset is an image, the <code>size</code> attribute can be used to
      generate the url for that size.

      *Usage:*
      <pre><code><r:asset:url [name="asset name" or id="asset id"] [size="icon|thumbnail"]></code></pre>
    }
    tag "asset:url" do |tag|
      asset, options = asset_and_options(tag)
      asset.thumbnail(options["size"] || "original")
    end
    tag("asset:thumbnail") { |tag| tag.render("asset:url", { "size" => "thumbnail" }.merge(tag.attr)) }

    desc %{
      Renders a link to the asset. If the asset is an image, the <code>size</code> attribute can be used to
      generate a link to that size.

      *Usage:*
      <pre><code><r:asset:link [name="asset name" or id="asset id"] [size="icon|thumbnail"] /></code></pre>
    }
    tag "asset:link" do |tag|
      asset, options = asset_and_options(tag)
      size = options.delete("size") || "original"
      anchor = options.delete("anchor").then { _1 ? "##{_1}" : "" }
      text = tag.double? ? tag.expand : options["text"] || asset.title
      attributes = options.except("text").transform_keys(&:downcase)
      "<a#{html_attributes({ "href" => "#{asset.thumbnail(size)}#{anchor}" }.merge(attributes))}>#{text}</a>"
    end

    private

    ORDER_BY = %w[position title caption asset_file_name asset_content_type asset_file_size created_at updated_at id].freeze
    private_constant :ORDER_BY

    def asset_and_options(tag)
      options = tag.attr.dup
      [find_asset(tag, options), options]
    end

    # The asset a tag names, or the one it's inside.
    def find_asset(tag, options)
      tag.locals.asset ||= if (title = options.delete("name") || options.delete("title"))
        Asset.newest_first.find_by(title:)
      elsif (id = options.delete("id"))
        Asset.find_by(id:)
      end
      tag.locals.asset || raise(TagError, "Asset not found.")
    end

    # The size a tag asks for, which the asset must have.
    def sized(asset, options, default = "original")
      size = options["size"] || default
      raise TagError, "asset #{asset.title} has no '#{size}' thumbnail" unless asset.has_style?(size)

      size
    end

    def page_assets(tag)
      attr = tag.attr
      by = (attr["by"] || "position").sub(/\A(page_attachments|assets)\./, "")
      order = (attr["order"] || "asc").downcase
      raise TagError, "r:assets: can't order by '#{attr["by"]}'" unless ORDER_BY.include?(by)
      raise TagError, %(r:assets: order must be "asc" or "desc") unless %w[asc desc].include?(order)

      assets = with_named_extensions(tag).reorder("#{by == "position" ? "page_attachments" : "assets"}.#{by} #{order}")
      assets = assets.limit(attr["limit"].to_i) if attr["limit"].present?
      assets = assets.offset(attr["offset"].to_i) if attr["offset"].present?
      assets
    end

    def with_named_extensions(tag)
      extensions = tag.attr["extensions"].to_s.split("|")
      extensions.any? ? tag.locals.page.assets.merge(Asset.with_extensions(extensions)) : tag.locals.page.assets
    end

    def enough_assets?(tag) = with_named_extensions(tag).count >= (tag.attr["min_count"] || 1).to_i

    def html_attributes(attributes)
      attributes.map { |name, value| %( #{name}="#{ERB::Util.html_escape_once(value.to_s)}") }.join
    end
  end
end
