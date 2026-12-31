module RadiantClipped
  # The extension's settings, with their old names, meanings and defaults.
  # The old paperclip.* settings (where files are kept, and cloud storage)
  # are Active Storage's now: see the site's config/storage.yml.
  module Settings
    DEFINITIONS = {
      "assets.max_asset_size" => { default: "5", type: :integer, units: "MB" },
      "assets.shrink_large_pictures?" => { default: "true" },
      "assets.display_size" => { default: "normal", allow_blank: true },
      "assets.insertion_size" => { default: "normal", allow_blank: true },
      "assets.create_image_thumbnails?" => { default: "true" },
      "assets.create_video_thumbnails?" => { default: "true" },
      "assets.create_pdf_thumbnails?" => { default: "true" },
      "assets.thumbnails.image" => { default: "normal:size=640x640>|small:size=320x320>" },
      "assets.thumbnails.video" => { default: "normal:size=640x640>,format=jpg|small:size=320x320>,format=jpg" },
      "assets.thumbnails.pdf" => { default: "normal:size=640x640>,format=jpg|small:size=320x320>,format=jpg" }
    }.freeze
    # The ones on Radiant's settings page.
    SHOWN = DEFINITIONS.keys.reject { _1.include?("thumbnails.") }.freeze

    module_function

    # Adds the settings to Radiant's, unless they're there already.
    def register(registry = ::Radiant::Config.definitions)
      DEFINITIONS.each do |key, options|
        next if registry[key] && !registry[key].empty?

        registry[key] = ::Radiant::Config::Definition.new(options.merge(definer: "radiant_clipped"))
      end
    end

    # A setting's value, or its default while the site hasn't set it.
    def [](key)
      value = ::Radiant::Config[key]
      value.nil? ? DEFINITIONS.dig(key, :default) : value
    end

    def on?(key) = ![false, "false"].include?(self[key])

    # The largest file that can be uploaded, in megabytes; 5 when unset.
    def max_megabytes = self["assets.max_asset_size"].to_i.then { _1.positive? ? _1 : 5 }

    # Thumbnail sizes from their setting, written name:size=640x640>,format=jpg
    # with | between them; size may be called geometry, or be on its own
    # (name:640x640>).
    def parse_styles(text)
      text.to_s.split("|").each_with_object({}) do |definition, styles|
        name, rule = definition.split(":", 2).map(&:strip)
        next if name.to_s.empty?

        options = rule.to_s.include?("=") ? rule.split(",").to_h { |pair| pair.split("=", 2).map(&:strip) } : { "size" => rule }
        styles[name] = { geometry: Geometry.parse(options["geometry"] || options["size"]),
                         format: options["format"].to_s.downcase.then { _1.empty? ? nil : _1 } }
      end
    end

    # Stores each default the site has no setting for, so they show on the
    # settings page.
    def store_defaults(table = RadiantClipped::ConfigRow)
      missing = DEFINITIONS.keys - table.where(key: DEFINITIONS.keys).pluck(:key)
      missing.each { |key| table.create!(key:, value: DEFINITIONS[key][:default]) }
    end
  end
end
