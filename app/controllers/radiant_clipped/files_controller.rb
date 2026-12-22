module RadiantClipped
  # Serves assets at the addresses Paperclip gave them, such as
  # /system/assets/12/normal/photo_normal.jpg, which are written into pages
  # and emails. Like the old files, anyone with the address can open one.
  class FilesController < ActionController::Base
    # Shown in the browser; anything else that Active Storage wouldn't show,
    # such as a web page or SVG, which could carry a script, is downloaded.
    INLINE = %r{\A(audio/|video/|text/plain\z)}

    def show
      asset = Asset.find_by(id: params[:id])
      return head(:not_found) unless asset && params[:filename] == asset.filename_for(params[:style])

      blob = patiently { asset.blob_for(params[:style]) }
      return head(:not_found) unless blob

      # A replaced file keeps its address, so browsers check for a new one.
      expires_in 5.minutes, public: true
      send_blob(blob) if stale?(strong_etag: blob.checksum, public: true)
    rescue Vips::Error, ActiveStorage::Error => e
      logger.warn "Asset #{params[:id]} couldn't be shown at #{params[:style]}: #{e.message}"
      expires_now
      head :not_found
    end

    private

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
