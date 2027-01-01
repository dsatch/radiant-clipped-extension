module RadiantClipped
  # What this adds to the page editor's "Add from the site" menu, if the CKEditor
  # extension is installed. The words are in the locale file, under site_forms.
  module EditorForms
    def self.add(editor = defined?(::RadiantCkEditorFilter) && ::RadiantCkEditorFilter)
      return unless editor.respond_to?(:form)

      order = { page: "", title: ' by="title" order="asc"', newest: ' by="created_at" order="desc"' }
      editor.form "page_files", group: :files, needs: "assets:each", block: true, here: true,
        fields: {
          as: { type: :choice, options: {
            list: "<ul>\n<r:assets:each%{kind}%{order}>\n  <li><r:asset:link /></li>\n</r:assets:each>\n</ul>",
            pictures: %(<r:assets:each extensions="jpg|jpeg|png|gif|webp"%{order}>\n) +
                      %(<r:asset:link><r:asset:image size="thumbnail" /></r:asset:link>\n</r:assets:each>)
          } },
          kind: { type: :menu, options: { all: "", pdf: ' extensions="pdf"' } },
          order: { type: :menu, options: order }
        },
        code: "%{as}"
      tags(editor) if editor.respond_to?(:tag)
    end

    # What its tags do, for the outline of tags inside tags. The words are under
    # site_tags.
    def self.tags(editor)
      editor.tag "assets:each", job: :each, in: :page, to: :asset,
        fields: { extensions: { type: :menu, options: %w[pdf jpg|jpeg|png|gif|webp] }, limit: { type: :number } }
      editor.tag "assets:first", job: :go, in: :page, to: :asset
      editor.tag "assets:last", job: :go, in: :page, to: :asset
      editor.tag "if_assets", job: :if, in: :page, opposite: true
      editor.tag "asset:link", job: :show, in: :asset, fields: { words: { type: :inside } }
      editor.tag "asset:image", job: :show, in: :asset, fields: { size: { type: :menu, options: %w[icon thumbnail], start: "thumbnail" } }
      editor.tag "asset:title", job: :show, in: :asset
      editor.tag "asset:caption", job: :show, in: :asset
    end
  end
end
