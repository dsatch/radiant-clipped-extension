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
      Gives access to one asset: an image or another file from the Assets tab. It
      renders nothing itself; use it around the tags below, or join their names to it,
      as in @<r:asset:url />@.

      Choose the asset by its @name@, which is its title in the Assets tab, or its @id@.
      They can go on this tag or on any of those below. If several assets have the same
      title, it is the newest. Inside @<r:assets:each>@ no name is needed: it is always the
      asset being listed.

      It gives an error if there is no such asset.

      *Usage:*

      <pre><code><r:asset name="Our logo"><r:image /> <r:caption /></r:asset>
      <r:asset:link id="12" /></code></pre>
    }
    tag "asset" do |tag|
      find_asset(tag, tag.attr.dup) unless tag.attr.empty?
      tag.expand
    end

    desc %{
      Gives access to the assets attached to the current page. It renders nothing itself;
      use it around @<r:each>@, @<r:first>@ and @<r:last>@, or join their names to it, as in
      @<r:assets:each>@.

      *Usage:*

      <pre><code><r:assets>...</r:assets></code></pre>
    }
    tag("assets") { |tag| tag.expand }
    desc %{
      Cycles through all assets attached to the current page. Inside this tag the
      @<r:asset>@ tags refer to each asset in turn, so they need no @name@ or @id@.

      * @limit@ and @offset@ render only so many assets, after skipping some
      * @by@ and @order@ control the order. By default it is @position@, the order on the page
      * @extensions@ renders only the files with these extensions, separated by @|@
      * @paginated="true"@ renders them a page at a time, with links to the other pages, as on @<r:children:each>@

      *Usage:*

      <pre><code><r:assets:each [limit="number"] [offset="number"] [order="asc|desc"]
        [by="position|title|caption|asset_file_name|asset_content_type|asset_file_size|created_at|updated_at|id"]
        [extensions="png|pdf|doc"] [paginated="true"] [per_page="number"]>
        <r:asset:link />
      </r:assets:each></code></pre>
    }
    tag "assets:each" do |tag|
      tag.locals.assets = page_assets(tag)
      tag.render("asset_list", tag.attr.dup, &tag.block)
    end

    # A list of assets, in pages with paginated="true". tag.locals.assets
    # must be set, but can be empty.
    desc %{
      Renders the list for @<r:assets:each>@, and isn't usually called directly. It gives an
      error where there is no list of assets.

      *Usage:*

      <pre><code><r:assets:each>...</r:assets:each></code></pre>
    }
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
      References the first asset attached to the current page. Renders nothing if it has
      none.

      *Usage:*

      <pre><code><r:assets:first><r:asset:image size="small" /></r:assets:first></code></pre>
    }
    tag "assets:first" do |tag|
      tag.expand if (tag.locals.asset = tag.locals.page.assets.first)
    end

    desc %{
      References the last asset attached to the current page. Renders nothing if it has
      none.

      *Usage:*

      <pre><code><r:assets:last>...</r:assets:last></code></pre>
    }
    tag "assets:last" do |tag|
      tag.expand if (tag.locals.asset = tag.locals.page.assets.last)
    end

    desc %{
      Renders the contained elements only if the current contextual page has one or
      more assets. The @min_count@ attribute specifies the minimum number of required
      assets. To count only some files, give their extensions in the @extensions@ attribute,
      separated by @|@.

      *Usage:*

      <pre><code><r:if_assets [min_count="number"] [extensions="png|jpg"]>...</r:if_assets></code></pre>
    }
    tag("if_assets") { |tag| tag.expand if enough_assets?(tag) }

    desc %{
      The opposite of @<r:if_assets>@: renders the contained elements only if the current
      contextual page has no assets, or fewer than @min_count@. Takes the same attributes.

      *Usage:*

      <pre><code><r:unless_assets [min_count="number"] [extensions="png|jpg"]>...</r:unless_assets></code></pre>
    }
    tag("unless_assets") { |tag| tag.expand unless enough_assets?(tag) }

    # The page's own title and address, inside an asset tag.
    desc %{
      Gives access to the title and address of the current page, inside an asset's tags,
      where @<r:title />@ is the asset's own.

      *Usage:*

      <pre><code><r:asset name="Our logo"><r:title /> on <r:page:title /></r:asset></code></pre>
    }
    tag("asset:page") { |tag| tag.expand }
    desc %{
      Renders the title of the current page, inside an asset's tags.

      *Usage:*

      <pre><code><r:asset:page:title /></code></pre>
    }
    tag("asset:page:title") { |tag| tag.locals.page.title }
    desc %{
      Renders the path of the current page, inside an asset's tags.

      *Usage:*

      <pre><code><r:asset:page:url /></code></pre>
    }
    tag("asset:page:url") { |tag| tag.locals.page.url }

    desc %{
      Renders how many pixels to put above an image to centre it vertically in a container.
      Give the container's height in the @container@ attribute, and the same @size@ as the
      image, which is @icon@ by default.

      *Usage:*

      <pre><code><r:asset:top_padding container="140" [size="icon"] /></code></pre>

      *Working example:*

      <pre><code><ul>
        <r:assets:each>
          <li style="height:140px">
            <img style="padding-top:<r:asset:top_padding size="small" container="140" />px"
                 src="<r:asset:url size="small" />" alt="<r:asset:title />" />
          </li>
        </r:assets:each>
      </ul></code></pre>
    }
    tag "asset:top_padding" do |tag|
      asset, options = asset_and_options(tag)
      raise TagError, "'container' attribute required" unless options["container"]

      size = sized(asset, options, "icon")
      ((options["container"].to_i - asset.height(size)) / 2).to_s
    end

    %w[height width].each do |dimension|
      desc %{
        Renders the #{dimension} of the asset in pixels, for an image or the picture made from a
        video or PDF. Without @size@ it is the #{dimension} of the original. It gives an error for a
        file whose dimensions aren't known.

        *Usage:*

        <pre><code><r:asset:#{dimension} [name="asset name" or id="asset id"] [size="small"] /></code></pre>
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
      Renders @horizontal@, @vertical@ or @square@, for the shape of an image or of the
      picture made from a video or PDF. For other files it is @unknown@. Useful as a class.

      *Usage:*

      <pre><code><li class="<r:asset:orientation [size="small"] />">...</li></code></pre>
    }
    tag "asset:orientation" do |tag|
      asset, options = asset_and_options(tag)
      asset.orientation(sized(asset, options))
    end

    desc %{
      Renders the width of an image divided by its height, such as 1.5. Renders nothing for a
      file whose size isn't known.

      *Usage:*

      <pre><code><r:asset:aspect [size="small"] /></code></pre>
    }
    tag "asset:aspect" do |tag|
      asset, options = asset_and_options(tag)
      asset.aspect(sized(asset, options)).to_s
    end

    desc %{
      Renders the contained elements only if the asset's content type matches the regular
      expression given in the @matches@ attribute. If the @ignore_case@ attribute is set to
      false, the match is case sensitive. By default, @ignore_case@ is set to true.

      For the usual kinds of file, tags such as @<r:asset:if_image>@ and @<r:asset:if_pdf>@
      are simpler.

      *Usage:*

      <pre><code><r:assets:each>
        <r:asset:if_content_type matches="^text/" [ignore_case="true|false"]>...</r:asset:if_content_type>
      </r:assets:each></code></pre>
    }
    tag "asset:if_content_type" do |tag|
      regexp = build_regexp_for(tag, tag.attr.dup)
      asset, = asset_and_options(tag)
      tag.expand if asset.asset_content_type.to_s.match?(regexp)
    end

    # Such as asset:if_image and asset:unless_video.
    AssetType.all.each do |type|
      desc %{
        Renders the contained elements only if the asset is #{type.name == :other ? "of none of the other kinds" : "of the kind \"#{type.name}\""}.

        *Usage:*

        <pre><code><r:assets:each>
          <r:asset:if_#{type.name}>...</r:asset:if_#{type.name}>
        </r:assets:each></code></pre>
      }
      tag("asset:if_#{type.name}") { |tag| tag.expand if asset_and_options(tag).first.public_send(:"#{type.name}?") }
      desc %{
        Renders the contained elements unless the asset is #{type.name == :other ? "of none of the other kinds" : "of the kind \"#{type.name}\""}.

        *Usage:*

        <pre><code><r:assets:each>
          <r:asset:unless_#{type.name}>...</r:asset:unless_#{type.name}>
        </r:assets:each></code></pre>
      }
      tag("asset:unless_#{type.name}") { |tag| tag.expand unless asset_and_options(tag).first.public_send(:"#{type.name}?") }
    end

    { title: "the title of the asset", caption: "the caption of the asset, if it has one",
      asset_file_name: "the name of the asset's file, such as @logo.png@",
      extension: "the extension of the asset's file, such as @png@",
      asset_content_type: "the content type of the asset's file, such as @image/png@",
      asset_file_size: "the size of the asset's file in bytes",
      id: "the asset's number, as used in the @id@ attribute of these tags" }.each do |method, what|
      desc %{
        Renders #{what}.

        *Usage:*

        <pre><code><r:asset:#{method} [name="asset name" or id="asset id"] /></code></pre>
      }
      tag("asset:#{method}") { |tag| asset_and_options(tag).first.public_send(method).to_s }
    end

    desc %{
      Renders the title of the asset, as @<r:asset:title />@ does.

      *Usage:*

      <pre><code><r:asset:name [id="asset id"] /></code></pre>
    }
    tag("asset:name") { |tag| tag.render("asset:title", tag.attr.dup) }
    desc %{
      Renders the name of the asset's file, such as @logo.png@.

      *Usage:*

      <pre><code><r:asset:filename [name="asset name" or id="asset id"] /></code></pre>
    }
    tag("asset:filename") { |tag| asset_and_options(tag).first.asset_file_name.to_s }

    desc %{
      Renders an image tag for the asset, with its title as the @alt@ text unless you give
      another. Any other attributes, such as @class@, are passed on to the image tag.

      The @size@ attribute chooses one of the sizes made from each image: @icon@ and
      @thumbnail@, which are small squares, or those in the @assets.thumbnails.image@ setting,
      which are @small@ and @normal@ unless the site has its own. Without it, the image is as
      it was uploaded. Videos and PDFs have pictures of these sizes too, so give a size for
      them. A size that doesn't exist gives an error.

      *Usage:*

      <pre><code><r:asset:image [name="asset name" or id="asset id"] [size="icon|thumbnail|small|normal"] [alt="description"] /></code></pre>
    }
    tag "asset:image" do |tag|
      asset, options = asset_and_options(tag)
      size = sized(asset, options)
      options.delete("size")
      options["alt"] ||= asset.title
      "<img#{html_attributes(options.merge("src" => asset.thumbnail(size)).sort)} />"
    end

    desc %{
      Embeds a Flash movie, with the @width@ and @height@ given or else the movie's own.
      Browsers no longer play Flash, so visitors see the content between the tags. Renders
      nothing if the asset isn't a Flash movie.

      *Usage:*

      <pre><code><r:asset:flash [name="asset name" or id="asset id"] [width="100"] [height="100"]>Fallback content</r:asset:flash></code></pre>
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
      Renders the address of the asset's file. For an image, video or PDF, the @size@
      attribute gives the address of its picture at that size; see @<r:asset:image />@ for the
      sizes. For other files, a size gives the address of an icon for that kind of file.

      *Usage:*

      <pre><code><r:asset:url [name="asset name" or id="asset id"] [size="icon|thumbnail|small|normal"] /></code></pre>
    }
    tag "asset:url" do |tag|
      asset, options = asset_and_options(tag)
      asset.thumbnail(options["size"] || "original")
    end
    desc %{
      Renders the address of the asset's @thumbnail@ picture, a small square, or of an icon
      for a kind of file without pictures. It is only the address, so put it in an image tag.

      *Usage:*

      <pre><code><img src="<r:asset:thumbnail />" alt="<r:asset:title />" /></code></pre>
    }
    tag("asset:thumbnail") { |tag| tag.render("asset:url", { "size" => "thumbnail" }.merge(tag.attr)) }

    desc %{
      Renders a link to the asset. The link's text is the asset's title, or the @text@
      attribute, or in a double tag what is between the tags. The @size@ attribute links to an
      image's picture at that size instead; see @<r:asset:image />@ for the sizes. @anchor@
      adds a pound sign (<code>#</code>) and its value to the address, and any other
      attributes, such as @class@, are passed on to the HTML @a@ tag.

      *Usage:*

      <pre><code><r:asset:link [name="asset name" or id="asset id"] [size="normal"] [text="link text"] /></code></pre>

      or

      <pre><code><r:asset:link [name="asset name" or id="asset id"]>link text here</r:asset:link></code></pre>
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
