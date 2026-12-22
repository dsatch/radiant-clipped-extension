module RadiantClipped
  # An asset attached to a page, in the page's order.
  class PageAttachment < ::ActiveRecord::Base
    self.table_name = "page_attachments"

    belongs_to :asset, class_name: "RadiantClipped::Asset", inverse_of: :page_attachments
    belongs_to :page, class_name: "::Page", inverse_of: :page_attachments

    before_create { self.position ||= self.class.where(page_id:).maximum(:position).to_i + 1 }
  end
end
