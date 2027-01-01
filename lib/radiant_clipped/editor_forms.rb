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
    end
  end
end
