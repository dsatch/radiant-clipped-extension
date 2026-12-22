module RadiantClipped
  # Brings an old site's asset files into Active Storage, from Paperclip's
  # folders (public/system/assets/12/original/photo.jpg). The assets table
  # comes with the site's database. The old files are only read, and an
  # asset that already has its file is left alone, so it can be run again.
  class FileImport
    Result = Struct.new(:imported, :already, :missing)

    def initialize(public_folder) = @folder = Pathname.new(public_folder)

    def run
      result = Result.new([], 0, [])
      Asset.with_attached_file.find_each do |asset|
        next result.already += 1 if asset.file.attached?

        path = @folder.join("system/assets", asset.id.to_s, "original", asset.asset_file_name.to_s)
        next result.missing << asset unless asset.asset_file_name.present? && path.file?

        bring_in(asset, path)
        result.imported << asset
      end
      result
    end

    private

    # The name, type and dates stay as they were. Sizes are filled in where
    # the old site had none.
    def bring_in(asset, path)
      type = asset.asset_content_type.presence || Marcel::MimeType.for(path, name: path.basename.to_s)
      width, height = asset.original_width, asset.original_height
      width, height = Asset.dimensions(path.to_s) if !asset.dimensions_known? && AssetType[:image].mime_types.include?(type)
      File.open(path, "rb") do |io|
        blob = ActiveStorage::Blob.create_and_upload!(io:, filename: asset.asset_file_name, content_type: type, identify: false,
                                                      metadata: { identified: true, analyzed: true })
        ActiveStorage::Attachment.insert({ name: "file", record_type: Asset.polymorphic_name, record_id: asset.id,
                                           blob_id: blob.id, created_at: Time.current })
      end
      asset.update_columns(asset_content_type: type, original_width: width, original_height: height,
                           uuid: asset.uuid.presence || SecureRandom.uuid)
    end
  end
end
