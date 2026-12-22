module RadiantClipped
  # Sending an asset's file, for FilesController, and for an extension that
  # limits who can open some.
  module ServingAssets
    # Shown in the browser; anything else that Active Storage wouldn't show,
    # such as a web page or SVG, which could carry a script, is downloaded.
    INLINE = %r{\A(audio/|video/|text/plain\z)}

    private

    # shared: whether shared caches may keep it. If not, a browser asks
    # again each time, so it's shown only while its reader may see it.
    def send_asset(asset, style, shared: true)
      blob = patiently { asset.blob_for(style) }
      return head(:not_found) unless blob

      if shared
        # A replaced file keeps its address, so browsers check for a new one.
        expires_in 5.minutes, public: true
      else
        response.cache_control.replace(no_cache: true, extras: ["private"])
      end
      send_blob(blob) if stale?(strong_etag: blob.checksum, public: shared || nil)
    rescue Vips::Error, ActiveStorage::Error => e
      logger.warn "Asset #{asset.id} couldn't be shown at #{style}: #{e.message}"
      expires_now
      head :not_found
    end

    def asset_at_address
      asset = Asset.find_by(id: params[:id])
      asset if asset && params[:filename] == asset.filename_for(params[:style])
    end

    BUSY = [ActiveRecord::QueryAborted, ActiveRecord::TransactionRollbackError].freeze
    private_constant :BUSY

    # A page of new thumbnails is made all at once, and each is recorded in
    # the database, which can be too busy (SQLite above all). They wait
    # their turn, for up to about two seconds.
    def patiently
      tries ||= 0
      yield
    rescue *BUSY
      raise if (tries += 1) > 10

      sleep(rand(0.05..0.3))
      retry
    end

    def send_blob(blob)
      type = blob.content_type_for_serving
      inline = type.match?(INLINE) || !blob.forced_disposition_for_serving
      headers["Content-Type"] = type
      headers["Content-Disposition"] = ActionDispatch::Http::ContentDisposition.format(
        disposition: inline ? "inline" : "attachment", filename: blob.filename.sanitized
      )
      headers["Accept-Ranges"] = "bytes"
      range = requested_range(blob)
      return if performed?

      if range
        headers["Content-Range"] = "bytes #{range.begin}-#{range.end}/#{blob.byte_size}"
        headers["Content-Length"] = range.size.to_s
        self.status = 206
        self.response_body = [blob.download_chunk(range)]
      else
        headers["Content-Length"] = blob.byte_size.to_s
        self.response_body = Enumerator.new { |body| blob.download { |chunk| body << chunk } }
      end
    end

    # The part a video player asks for, at most 5 MB of it at a time. More
    # than one part gets the whole file.
    def requested_range(blob)
      ranges = Rack::Utils.get_byte_ranges(request.headers["Range"], blob.byte_size)
      return if ranges.nil? || ranges.size > 1
      return head(:range_not_satisfiable) if ranges.empty?

      ranges.first.begin..[ranges.first.end, ranges.first.begin + 5.megabytes - 1].min
    end
  end
end
