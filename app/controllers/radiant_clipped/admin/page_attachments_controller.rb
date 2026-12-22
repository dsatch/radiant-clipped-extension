module RadiantClipped
  module Admin
    # An asset for the page form's list, when it's chosen. It's attached
    # when the page is saved.
    class PageAttachmentsController < ::ApplicationController
      helper RadiantClipped::AssetsHelper

      def new
        asset = Asset.find_by(id: params[:asset_id])
        return head(:not_found) unless asset

        render partial: "radiant_clipped/admin/page_attachments/attachment", formats: [:html],
               locals: { attachment: PageAttachment.new(asset:) }
      end
    end
  end
end
