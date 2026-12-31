module RadiantClipped
  module Admin
    # The Assets tab, from the old Admin::AssetsController. Everyone with a
    # Radiant login can use it, as before; only administrators can make
    # every thumbnail again.
    class AssetsController < ::Admin::ResourceController
      helper RadiantClipped::AssetsHelper
      model_class Asset
      paginate_models per_page: 50
      before_action :load_model, only: %i[new create edit update remove destroy refresh]
      require_role :admin, only: %i[confirm_refresh regenerate], denied_url: { action: "index" },
                           denied_message: "You must have admin privileges to refresh the whole asset set."

      # The asset list alone, for the search as you type and the page form.
      def index
        return super unless request.xhr?

        render partial: "radiant_clipped/admin/assets/list", formats: [:html],
               locals: { assets: @assets, picking: params[:picking].present? }
      end

      # Each chosen file becomes an asset. From the page form, answers with
      # the new assets for the page's list.
      def create
        files = Array(params.dig(:asset, :files)).compact_blank
        saved, failed = (files.presence || [nil]).map { |upload| Asset.new(**details, upload:) }.partition(&:save)
        return render_for_page(saved, failed) if params[:for_attachment]
        return refuse(saved, failed) if failed.any?

        @asset = saved.last
        flash[:notice] = made_smaller(saved)
        redirect_to continue_url(params), status: :see_other
      end

      def update
        @asset.update!(params.require(:asset).permit(:title, :caption, :upload))
        flash[:notice] = made_smaller([@asset])
        response_for :update
      end

      # Makes one asset's thumbnails again.
      def refresh
        @asset.regenerate!
        flash[:notice] = t("clipped_extension.thumbnails_refreshed")
        redirect_to edit_admin_asset_path(@asset), status: :see_other
      end

      def confirm_refresh = render(:refresh)

      def regenerate
        Asset.find_each(&:regenerate!)
        flash[:notice] = t("clipped_extension.all_thumbnails_refreshed")
        redirect_to admin_assets_path, status: :see_other
      end

      private

      def details = params.require(:asset).permit(:title, :caption).to_h.symbolize_keys

      # The assets this user is shown, for an extension to narrow.
      def listed = Asset.all

      def load_models
        assets = listed.newest_first.with_attached_file
        assets = assets.matching(params[:search]) if params[:search].present?
        @types = Array(params[:filter]).map(&:to_s) & AssetType.known_types.map(&:to_s)
        assets = assets.of_types(@types) if @types.any?
        self.models = paginated? ? assets.paginate(pagination_parameters) : assets
      end

      def refuse(saved, failed)
        @asset = failed.first
        flash.now[:error] = failure(failed)
        uploaded = t("clipped_extension.uploaded", files: saved.map(&:asset_file_name).to_sentence) if saved.any?
        flash.now[:notice] = [uploaded, made_smaller(saved)].compact.join(". ").presence
        render :new, status: :unprocessable_entity
      end

      def render_for_page(saved, failed)
        return render(plain: failure(failed), status: :unprocessable_entity) if saved.empty?

        attachments = saved.map { |asset| PageAttachment.new(asset:) }
        response.headers["X-Asset-Errors"] = ERB::Util.url_encode(failure(failed)) if failed.any?
        made_smaller(saved)&.then { response.headers["X-Asset-Notes"] = ERB::Util.url_encode(_1) }
        render partial: "radiant_clipped/admin/page_attachments/attachment", collection: attachments, formats: [:html]
      end

      # Says which pictures were made smaller to fit the upload limit.
      def made_smaller(saved)
        files = saved.select(&:shrunk_from).map do |asset|
          from, to = [asset.shrunk_from, asset.asset_file_size].map { helpers.number_to_human_size(_1) }
          t("clipped_extension.smaller_file", file: asset.asset_file_name, from:, to:)
        end
        t("clipped_extension.made_smaller", files: files.to_sentence) if files.any?
      end

      def failure(failed)
        failed.map { |asset| [asset.asset_file_name, asset.errors.map(&:message).to_sentence].compact.join(": ") }.join(" ")
      end

      def model_symbol = :asset
      def plural_model_symbol = :assets
      def humanized_model_name = t("clipped_extension.asset")
      def edit_model_path = edit_admin_asset_path(params[:id])
      def index_page_for_model = { action: "index" }
    end
  end
end
