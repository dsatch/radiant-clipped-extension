module RadiantClipped
  # A kind of file: images, video, PDFs and so on. It says which files it
  # covers, the icon they have, the Radius tag that shows them, and whether
  # thumbnails are made of them. Another extension can add its own from an
  # initializer:
  #
  #   RadiantClipped::AssetType.new(:map, extensions: %w[kml], mime_types: %w[application/vnd.google-earth.kml+xml])
  class AssetType
    # The sizes every kind with thumbnails has, for the admin pages. The
    # rest are the site's, in the assets.thumbnails.* settings.
    STANDARD_STYLES = {
      "native" => { geometry: Geometry.parse(""), format: "jpg" },
      "icon" => { geometry: Geometry.parse("42x42#"), format: "png" },
      "thumbnail" => { geometry: Geometry.parse("100x100#"), format: "png" }
    }.freeze

    @types = {}
    class << self
      def all = @types.values
      def [](name) = @types[name.to_s]
      alias find []
      def known_types = all.map(&:name)
      def known_mime_types = all.flat_map(&:mime_types)

      # By the file's extension first, then its content type, as before.
      def for(filename, content_type)
        extension = File.extname(filename.to_s).delete_prefix(".").downcase
        all.find { _1.extensions.include?(extension) } || all.find { _1.mime_types.include?(content_type) } || self[:other]
      end

      def register(type) = @types[type.name.to_s] = type
    end

    attr_reader :name, :icon, :default_radius_tag, :extensions, :mime_types

    def initialize(name, icon: name, default_radius_tag: "link", thumbnails: false, extensions: [], mime_types: [])
      @name = name.to_sym
      @icon = icon.to_s
      @default_radius_tag = default_radius_tag.to_s
      @thumbnails = thumbnails
      @extensions = extensions
      @mime_types = mime_types
      self.class.register(self)
    end

    def plural = name.to_s.pluralize
    def thumbnails? = @thumbnails && Settings.on?("assets.create_#{name}_thumbnails?")

    def styles
      return {} unless thumbnails?

      Settings.parse_styles(Settings["assets.thumbnails.#{name}"]).merge(STANDARD_STYLES)
    end

    new :image, default_radius_tag: "image", thumbnails: true, extensions: %w[jpg jpeg png gif webp],
                mime_types: %w[image/png image/x-png image/jpeg image/pjpeg image/jpg image/gif image/webp]
    new :video, thumbnails: true, mime_types: %w[
      application/x-mp4 video/mpeg video/quicktime video/x-la-asf video/x-ms-asf video/x-msvideo video/x-sgi-movie
      video/x-flv flv-application/octet-stream video/3gpp video/3gpp2 video/3gpp-tt video/BMPEG video/BT656 video/CelB
      video/DV video/H261 video/H263 video/H263-1998 video/H263-2000 video/H264 video/JPEG video/MJ2 video/MP1S
      video/MP2P video/MP2T video/mp4 video/MP4V-ES video/MPV video/mpeg4 video/mpeg4-generic video/nv video/parityfec
      video/pointer video/raw video/rtx video/ogg video/webm
    ]
    new :audio, mime_types: %w[audio/mp3 audio/mpeg audio/mpg audio/ogg application/ogg audio/x-ms-wma
                               audio/vnd.rn-realaudio audio/x-wav]
    new :font, extensions: %w[ttf otf eot woff]
    new :flash, default_radius_tag: "flash", extensions: %w[swf], mime_types: %w[application/x-shockwave-flash application/vnd.adobe.flash.movie]
    new :pdf, icon: "document", thumbnails: true, extensions: %w[pdf], mime_types: %w[application/pdf application/x-pdf]
    new :document, mime_types: %w[application/msword application/rtf application/vnd.ms-excel
                                  application/vnd.ms-powerpoint application/vnd.ms-project application/vnd.ms-works
                                  text/plain text/html]
    new :other, icon: "unknown"
  end
end
