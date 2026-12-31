module RadiantClipped
  # A file for the site: an image, document, video and so on, with a title
  # and caption. The file is kept by Active Storage; its name, type and size
  # are also in the old columns, which the tags and searches use.
  class Asset < ::ActiveRecord::Base
    self.table_name = "assets"
    include ::UserActionStamps

    has_one_attached :file
    has_many :page_attachments, class_name: "RadiantClipped::PageAttachment", inverse_of: :asset, dependent: :destroy
    has_many :pages, through: :page_attachments, class_name: "::Page"
    belongs_to :created_by, class_name: "::User", optional: true
    belongs_to :updated_by, class_name: "::User", optional: true

    # The file being uploaded, and its size if it was made smaller to fit.
    attr_reader :upload, :shrunk_from

    validates :title, length: { maximum: 255 }
    validates :caption, length: { maximum: 255 }
    validate :check_upload
    before_save :assign_title, :assign_uuid

    scope :newest_first, -> { order(created_at: :desc, id: :desc) }
    scope :matching, lambda { |term|
      like = "%#{sanitize_sql_like(term.to_s.downcase, "!")}%"
      where("LOWER(assets.asset_file_name) LIKE :like ESCAPE '!' OR LOWER(assets.title) LIKE :like ESCAPE '!' " \
            "OR LOWER(assets.caption) LIKE :like ESCAPE '!'", like:)
    }
    scope :with_extensions, lambda { |extensions|
      extensions.map { |ext| where("LOWER(assets.asset_file_name) LIKE ?", "%.#{sanitize_sql_like(ext.downcase)}") }
                .reduce(:or) || none
    }
    scope :of_types, lambda { |names|
      names.filter_map { AssetType[_1] }.map { |type| with_extensions(type.extensions).or(where(asset_content_type: type.mime_types)) }
           .reduce(:or) || none
    }

    # image?, video?, pdf? and so on, by content type.
    AssetType.all.each do |type|
      define_method(:"#{type.name}?") { type.mime_types.include?(asset_content_type) }
    end
    def other? = !AssetType.known_mime_types.include?(asset_content_type)

    # The file from the upload form, or any IO with a name. A blank field is
    # no change.
    def upload=(io)
      return if io.blank?

      @upload = io
      name = io.respond_to?(:original_filename) ? io.original_filename : File.basename(io.path)
      path = io.respond_to?(:tempfile) ? io.tempfile.path : io.path
      self.asset_file_name = name.gsub(/[^A-Za-z0-9.\-_]+/, "_") # as Paperclip did
      self.asset_content_type = Marcel::MimeType.for(Pathname.new(path), name:)
      self.asset_file_size = File.size(path)
      self.original_extension = File.extname(asset_file_name)
      self.original_width, self.original_height = image? ? self.class.dimensions(path) : nil
      @shrunk_from = nil
      contents = asset_file_size > max_bytes ? shrink(path) : File.open(path, "rb")
      return unless contents

      self.file = { io: contents, filename: asset_file_name, content_type: asset_content_type,
                    identify: false, metadata: { identified: true, analyzed: true } }
    end

    # An image's width and height the right way up, or nil if it can't be read.
    def self.dimensions(path)
      image = Vips::Image.new_from_file(path)
      size = [image.width, image.height]
      turned = image.get_typeof("orientation").nonzero? && image.get("orientation") >= 5
      turned ? size.reverse : size
    rescue Vips::Error
      nil
    end

    # Whether anyone can open the file. An extension can limit it.
    def public_file? = true

    def asset_type = AssetType.for(asset_file_name, asset_content_type)
    def styles = asset_type.styles
    def basename = asset_file_name && File.basename(asset_file_name, ".*")
    def original?(style) = style.blank? || style.to_s == "original"

    # Whether there's an image of the asset at a size: "original" always is.
    def has_style?(style = "original")
      original?(style) || (styles.key?(style.to_s) && file.attached? && file.representable?)
    end

    def extension(style = "original")
      own = File.extname(asset_file_name.to_s).delete_prefix(".").downcase.presence
      original?(style) ? own : styles.dig(style.to_s, :format) || own
    end

    # The address of the file, or of its image at a size, as it has always
    # been. A size the asset has no image for gives the icon for its kind.
    def thumbnail(style = "original")
      return address(style) if has_style?(style)

      icon = [style, "icon"].map { "radiant_clipped/#{asset_type.icon}_#{_1}.png" }
                            .find { Engine.root.join("app/assets/images", _1).exist? }
      ActionController::Base.helpers.image_path(icon)
    end
    alias url thumbnail

    def filename_for(style = "original")
      return asset_file_name if original?(style)

      ["#{basename}_#{style}", extension(style)].compact.join(".")
    end

    def address(style = "original")
      "/system/assets/#{id}/#{original?(style) ? "original" : style}/#{ERB::Util.url_encode(filename_for(style))}"
    end

    # The stored file at a size, made the first time it's asked for.
    def blob_for(style = "original")
      return unless file.attached? && has_style?(style)
      return file.blob if original?(style)

      source = file.variable? ? file.blob : preview_blob
      changes = changes_for(style)
      changes.empty? ? source : source.variant(changes).processed.image.blob
    end

    # Forgets the images made at each size, so they're made again.
    def regenerate!
      return unless file.attached?

      blobs = [file.blob]
      blobs << file.blob.preview_image.blob if file.blob.preview_image.attached?
      blobs.each { |blob| blob.variant_records.destroy_all }
    end

    def dimensions_known? = original_width? && original_height?

    # [width, height] at a size; [0, 0] when they aren't known.
    def dimensions(style = "original")
      return [original_width.to_i, original_height.to_i] if original?(style)

      styles.fetch(style.to_s)[:geometry].result(original_width, original_height) || [0, 0]
    end

    def width(style = "original") = dimensions(style).first
    def height(style = "original") = dimensions(style).last

    # Width divided by height.
    def aspect(style = "original")
      width, height = dimensions(style)
      height.zero? ? nil : width.to_f / height
    end

    def orientation(style = "original")
      case aspect(style)
      when nil then "unknown"
      when ...1.0 then "vertical"
      when 1.0 then "square"
      else "horizontal"
      end
    end

    # The pages an asset is used on: those it's attached to, and those with
    # its tag or address in their text.
    def used_on
      attached = page_attachments.pluck(:page_id)
      written = ::PagePart.where("content LIKE ? OR content LIKE ?", "%/system/assets/#{id}/%", "%<r:asset%")
                          .pluck(:page_id, :content).select { |_, content| written_in?(content) }.map(&:first)
      ::Page.where(id: attached | written).order(:title)
    end

    def written_in?(text)
      return true if text.include?("/system/assets/#{id}/")

      text.scan(/<r:assets?\b[^>]*>/).any? do |tag|
        tag.match?(/\sid\s*=\s*(["'])#{id}\1/) || tag[/\s(?:name|title)\s*=\s*"([^"]*)"/, 1].then { _1.present? && _1 == title }
      end
    end

    private

    def max_bytes = Settings.max_megabytes.megabytes

    # A picture that's too big, made smaller: nil if it can't be.
    def shrink(path)
      return unless SmallerPicture.wanted?(asset_content_type)

      smaller = SmallerPicture.make(path, asset_content_type, max_bytes) or return
      @shrunk_from = asset_file_size
      self.asset_file_size = smaller.data.bytesize
      self.original_width, self.original_height = smaller.width, smaller.height
      StringIO.new(smaller.data)
    end

    def check_upload
      if upload.nil?
        errors.add(:upload, :blank) if new_record?
      elsif asset_file_size > max_bytes
        # A picture has its own, higher limit when it would be made smaller.
        most = SmallerPicture::MAX_MEGABYTES
        if SmallerPicture.wanted?(asset_content_type) && asset_file_size > most.megabytes && most > Settings.max_megabytes
          errors.add(:upload, :picture_too_big, count: most)
        else
          errors.add(:upload, :asset_too_big, count: Settings.max_megabytes)
        end
      end
    end

    def assign_title = self.title = (basename unless title?) || title
    def assign_uuid = self.uuid = uuid.presence || SecureRandom.uuid

    # A picture of a PDF's first page, or of a video.
    def preview_blob = file.blob.preview({}).processed.image.blob

    # What Active Storage does to the file for a size. An image's own size is
    # known, so it's made exactly the size the page is told.
    def changes_for(style)
      rule = styles.fetch(style.to_s)
      geometry = rule[:geometry]
      changes = {}
      if !geometry.blank? && file.variable? && dimensions_known?
        size = geometry.result(original_width, original_height)
        changes[:resize_to_fill] = size unless size == [original_width, original_height]
      elsif !geometry.blank?
        resize = { "#" => :resize_to_fill, "!" => :resize_to_fill, ">" => :resize_to_limit }.fetch(geometry.modifier, :resize_to_fit)
        changes[resize] = [geometry.width, geometry.height].map { _1.zero? ? nil : _1 }
      end
      changes[:format] = rule[:format].to_sym if rule[:format]
      # Transparent parts go white in a JPEG.
      changes[:saver] = { background: [255, 255, 255] } if %w[jpg jpeg].include?(rule[:format])
      changes
    end
  end
end
