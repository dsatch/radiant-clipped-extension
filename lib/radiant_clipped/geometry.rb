module RadiantClipped
  # Thumbnail sizes, as the assets.thumbnails.* settings write them
  # (ImageMagick's geometry, and Paperclip's #), and the size an image comes
  # out at, so a page can give an image's width and height without opening
  # the file.
  #
  #   640x640   fit inside, larger or smaller    640x640>  only shrink
  #   640x640<  only enlarge                     100x100#  fill and crop
  #   640x640^  cover, without cropping          50%       percentage
  #   180000@   at most this many pixels         640x, x480  one side
  #   640x480!  exactly this size (cropped here, where ImageMagick stretched)
  Geometry = Struct.new(:width, :height, :modifier) do
    def self.parse(text)
      return text if text.is_a?(self)

      match = text.to_s.strip.match(/\A(\d*)x?(\d*)([><#@%^!])?\z/)
      match ? new(match[1].to_i, match[2].to_i, match[3]) : new(0, 0, nil)
    end

    def blank? = width.zero? && height.zero?

    # The [width, height] an image of original_width by original_height
    # comes out at, or nil when its size isn't known.
    def result(original_width, original_height)
      return [width, height] if %w[# !].include?(modifier) && width.positive? && height.positive?

      w, h = original_width.to_i, original_height.to_i
      return if w.zero? || h.zero?
      return [w, h] if blank?

      across, down = scales(w, h)
      [w * across, h * down].map { |side| [side.round, 1].max }
    end

    private

    def scales(w, h)
      case modifier
      when "%" then [width / 100.0, (height.zero? ? width : height) / 100.0]
      when "@" then [Math.sqrt(width.to_f / (w * h))] * 2
      else
        sides = [(width.to_f / w if width.positive?), (height.to_f / h if height.positive?)].compact
        scale = modifier == "^" ? sides.max : sides.min
        scale = 1 if (modifier == ">" && scale > 1) || (modifier == "<" && scale < 1)
        [scale, scale]
      end
    end
  end
end
