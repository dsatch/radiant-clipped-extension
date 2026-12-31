module RadiantClipped
  # A picture over the upload limit, made small enough to keep: at most
  # LONGEST pixels on its longest side, and less if that's still over the
  # limit. It's turned the right way up. The one uploaded isn't kept.
  class SmallerPicture
    LONGEST = 3000
    QUALITY = 88
    # Larger files aren't tried, nor files that open into a huge picture.
    MAX_MEGABYTES = 50
    MAX_PIXELS = 100_000_000
    SAVED_AS = { "image/jpeg" => ".jpg", "image/pjpeg" => ".jpg", "image/jpg" => ".jpg",
                 "image/png" => ".png", "image/x-png" => ".png", "image/webp" => ".webp" }.freeze

    attr_reader :data, :width, :height

    def self.wanted?(type) = Settings.on?("assets.shrink_large_pictures?") && SAVED_AS.key?(type)

    # The smaller picture, or nil if it can't be made: a moving one would
    # stop moving.
    def self.make(path, type, max_bytes)
      return if File.size(path) > MAX_MEGABYTES.megabytes

      picture = new(path.to_s, SAVED_AS.fetch(type), max_bytes)
      picture if picture.made?
    rescue Vips::Error
      nil
    end

    def initialize(path, format, max_bytes)
      @path, @format, @max_bytes = path, format, max_bytes
    end

    def made?
      original = Vips::Image.new_from_file(@path)
      return false if original.width * original.height > MAX_PIXELS || moving?(original)

      side = [[original.width, original.height].max, LONGEST].min
      loop do
        write(side)
        return true if data.bytesize <= @max_bytes
        return false if side < 100

        side = (side * [Math.sqrt(@max_bytes.to_f / data.bytesize) * 0.95, 0.9].min).floor
      end
    end

    private

    def moving?(image) = image.get_typeof("n-pages").nonzero? && image.get("n-pages") > 1

    def write(side)
      image = Vips::Image.thumbnail(@path, side, height: side, size: :down, export_profile: "srgb")
      @width, @height = image.width, image.height
      @data = image.write_to_buffer(@format, **(@format == ".png" ? {} : { Q: QUALITY }))
    end
  end
end
