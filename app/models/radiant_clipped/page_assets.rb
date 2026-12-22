module RadiantClipped
  # A page's assets, saved with the page form.
  module PageAssets
    extend ActiveSupport::Concern

    FORM_FIELDS = %w[id asset_id position _destroy].freeze

    included do
      has_many :page_attachments, -> { order(:position, :id) }, class_name: "RadiantClipped::PageAttachment",
                                                                 inverse_of: :page, dependent: :destroy
      has_many :assets, through: :page_attachments, class_name: "RadiantClipped::Asset"
      accepts_nested_attributes_for :page_attachments, allow_destroy: true
      prepend FormFields
    end

    # Only an attachment's own fields are taken from the form, so it can't
    # put an asset on another page.
    module FormFields
      def page_attachments_attributes=(attributes)
        attributes = attributes.to_unsafe_h if attributes.respond_to?(:to_unsafe_h)
        list = attributes.is_a?(Hash) ? attributes.values : Array(attributes)
        super(list.map { |each| (each.respond_to?(:to_unsafe_h) ? each.to_unsafe_h : each).stringify_keys.slice(*FORM_FIELDS) })
      end
    end
  end
end
