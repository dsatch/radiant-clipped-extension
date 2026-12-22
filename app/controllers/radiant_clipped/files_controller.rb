module RadiantClipped
  # Serves assets at the addresses Paperclip gave them, such as
  # /system/assets/12/normal/photo_normal.jpg, which are written into pages
  # and emails. Like the old files, anyone with the address can open one,
  # unless an extension says it isn't public: that extension serves those.
  class FilesController < ActionController::Base
    include ServingAssets

    def show
      asset = asset_at_address
      return head(:not_found) unless asset
      return head(:forbidden) unless asset.public_file?

      send_asset(asset, params[:style])
    end
  end
end
