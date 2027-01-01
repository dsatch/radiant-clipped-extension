# Clipped: assets for Radiant

Asset management for Radiant CMS: upload images and other files, attach them to pages, and show them with Radius tags. Radiant makes the thumbnails.

This is the `rails8` branch, for Radiant on Rails 8. The gem is `radiant_clipped`. The old extension is in `legacy/`, unchanged, at the version the NZFFA and Specialty Timbers NZ sites run (d55f7e3).

## What it does

- **The Assets tab** lists, searches, filters, uploads, edits, replaces and removes files.
- **Drop files** from your computer anywhere on the Assets tab, or on a page's assets. The upload form opens with them chosen, so you can add a title or a limit first.
- **On the page form**, attach files to a page, put them in order, and insert one at the cursor. In CKEditor, inserting puts in the picture itself (or a link); in a text box, its Radius tag.
- **In [CKEditor](https://github.com/dsatch/radiant-ck_editor_filter-extension)**, on pages and messages, a toolbar button opens the assets. Pictures dropped or pasted into the text are uploaded and shown there. Other files open the upload form first, so you can add a title or a limit, and then go in as a link. You can also drag an attached asset into the text. Assets added this way aren't attached to the page.
- **Radius tags**: `r:assets:each`, `r:asset:image`, `r:asset:link`, `r:asset:url` and the rest are listed under Available Tags on the page form.
- **This page's files or pictures**, in CKEditor's **Add from the site** menu, lists a page's assets without writing tags.
- **Used on these pages** is listed when you edit or remove an asset: the pages it's attached to, and those with its tag or address in their text. It doesn't look in snippets, layouts or messages.

Anyone who can log in to Radiant can add, replace and remove any asset, as before. With [page permissions](https://github.com/dsatch/radiant-page_reader_group_permissions-extension) installed, users limited to their group's pages can't open the Assets tab, but can still use assets on those pages. Anyone with a file's address can open it, even if the page it's on is restricted, as before; the [downloads extension](https://github.com/dsatch/radiant-downloads-extension) can limit files to groups.

## Installing

    gem "radiant_clipped", github: "dsatch/radiant-clipped-extension", branch: "rails8"

Then copy and run its migration. The server needs [libvips](https://www.libvips.org) for thumbnails, poppler for pictures of PDFs, and ffmpeg for pictures of videos. Without poppler or ffmpeg, those files show an icon.

Files are kept by Active Storage, wherever the site's `config/storage.yml` says.

## Moving an old site

The tables keep their names, so the assets and page attachments carry over. The migration adds only what's missing. Then bring in the files from the old site's `public` folder:

    bundle exec rake "radiant_clipped:import_files[/path/to/old/public]"

It copies the originals, leaves the old files alone, lists any that are missing, and can be run again. Files keep their addresses (`/system/assets/12/normal/photo_normal.jpg`), so links in pages and emails still work. Remove the old `public/system/assets` folder from the new site if it's there, or the web server may go on showing the old files.

## Settings

The first seven are on Radiant's settings page.

| Setting | Default | |
| --- | --- | --- |
| `assets.max_asset_size` | 5 | largest upload, in MB |
| `assets.shrink_large_pictures?` | true | makes a larger picture fit the limit, see below |
| `assets.display_size` | normal | size shown when editing an asset |
| `assets.insertion_size` | normal | size inserted in a page |
| `assets.create_image_thumbnails?` | true | also `video` and `pdf` |
| `assets.thumbnails.image` | `normal:size=640x640>\|small:size=320x320>` | sizes, also for `video` and `pdf` |

A JPEG, PNG or WebP picture over the limit is made smaller instead of being refused: at most 3,000 pixels on its longest side, and less if it's still too big. The uploader is told, and the original isn't kept. Pictures over 50 MB and moving ones are refused. The web server's own limit has to allow what people send, such as nginx's `client_max_body_size 100m;`: one form can send several files.

The `icon` (42x42), `thumbnail` (100x100) and `original` sizes are always there. The old `paperclip.*` settings aren't used: `config/storage.yml` replaces them.

## Changes from the old extension

- **Thumbnails are made when first viewed**, not on upload. Regenerating deletes them, to be made again.
- **WebP** files count as images. Thumbnails of animated GIFs are still.
- **Web pages and SVG files are downloaded**, not shown, as they can carry scripts. The file's type comes from the file, not from the browser.
- **`<r:asset id="12">…</r:asset>`** works; it used to fail. So does the Fonts filter.
- **`by` and `order` in `r:assets:each`** accept only an asset's columns, and `asc` or `desc`.
- **`!` in a size crops** to that size, where it stretched the picture.
- **Deleting a page** removes its attachments, not the assets.
- **The page form** can't attach an asset to a different page.
- **Buttons are always visible**, where they appeared on hover.

## Tests

    bundle exec rake

They use a temporary SQLite database. To run them on MySQL, make an empty database for each of `rake test` and `rake test:migration` and name it in `TEST_DATABASE_URL`, such as `trilogy://root@127.0.0.1/assets_test`.

## Acknowledgements

Keith Bingman wrote the original, as paperclipped. William Ross, Benny Degezelle, John W. Long, Jim Gay, Gerrit Kaiser, John Muhl, Andrew vonderLuft and many others worked on it after that. Rails 8 version by Dean Satchell.

## Licence

MIT. See [LICENSE](LICENSE).
