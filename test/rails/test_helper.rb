# Boots Radiant, from the radiant gem, with this extension loaded, on an
# empty database in a temporary folder.
require "tmpdir"
require "fileutils"
ENV["RAILS_ENV"] = "test"
database_dir = Dir.mktmpdir("radiant_clipped_test")
TEST_FILES = "#{database_dir}/files".freeze
# After the tests, not at_exit: that comes first when Minitest is already loaded.
require "minitest"
Minitest.after_run { FileUtils.remove_entry(database_dir) }
# On MySQL instead, if TEST_DATABASE_URL names an empty database.
ENV["DATABASE_URL"] = ENV["TEST_DATABASE_URL"] || "sqlite3:#{database_dir}/test.sqlite3"

radiant = Gem.loaded_specs.fetch("radiant").full_gem_path
require File.join(radiant, "config/environment")

# Radiant's tables, then this extension's (see the reader's test helper).
ActiveRecord.maintain_test_schema = false
ActiveRecord::Schema.verbose = false
ActiveRecord::Migration.verbose = false
load File.join(radiant, "db/schema.rb")
schema_migrations = ActiveRecord::SchemaMigration.new(ActiveRecord::Base.connection_pool)
migrations = ActiveRecord::MigrationContext.new(RadiantClipped::Engine.root.join("db/migrate").to_s)
migrations.migrations.each { schema_migrations.delete_version(_1.version.to_s) }
migrations.migrate

# Uploaded files go in the temporary folder too, not in the radiant gem's.
ActiveStorage::Blob.services = ActiveStorage::Service::Registry.new({ test: { service: "Disk", root: "#{database_dir}/storage" } })
ActiveStorage::Blob.service = ActiveStorage::Blob.services.fetch(:test)

require "rails/test_help"

# Radiant keeps its settings in the cache, and a file in its own tmp folder
# to say when they change. Test runs at the same time would share both, and
# read each other's settings.
Rails.cache = ActiveSupport::Cache::MemoryStore.new
Radiant::Config.define_singleton_method(:cache_path) { database_dir }
ActiveSupport::TestCase.setup { Radiant::Config.initialize_cache }

module AssetFixtures
  Upload = Rack::Test::UploadedFile

  # Files made for the test, removed with the database.
  FILES = TEST_FILES
  FileUtils.mkdir_p(FILES)

  # A picture: red on the left half, blue on the right.
  def picture(name = "photo.jpg", width: 1200, height: 600, **saver)
    path = "#{FILES}/#{name}"
    red = Vips::Image.black(width / 2, height).new_from_image([200, 0, 0])
    blue = red.new_from_image([0, 0, 200])
    red.join(blue, :horizontal).copy(interpretation: :srgb).cast(:uchar).write_to_file(path, **saver)
    path
  end

  def text_file(name, content = "Hello")
    "#{FILES}/#{name}".tap { File.binwrite(_1, content) }
  end

  # A one-page PDF, its size in points.
  def pdf(name = "form.pdf", width: 600, height: 1200)
    objects = ["<</Type/Catalog/Pages 2 0 R>>", "<</Type/Pages/Kids[3 0 R]/Count 1>>", "<</Type/Page/Parent 2 0 R/MediaBox[0 0 #{width} #{height}]>>"]
    body = +"%PDF-1.4\n"
    offsets = objects.each_with_index.map { |object, i| body.bytesize.tap { body << "#{i + 1} 0 obj#{object}endobj\n" } }
    xref = body.bytesize
    body << "xref\n0 4\n0000000000 65535 f \n" << offsets.map { format("%010d 00000 n \n", _1) }.join
    text_file(name, body << "trailer<</Size 4/Root 1 0 R>>\nstartxref\n#{xref}\n%%EOF")
  end

  def upload(path, type = "application/octet-stream") = Upload.new(path, type)
  def asset(path = picture, **attributes) = RadiantClipped::Asset.create!(upload: upload(path), **attributes)

  def page(title = "Home", parent: nil, body: "", **attributes)
    Page.create!(title:, slug: parent ? title.parameterize : "/", breadcrumb: title, status_id: 100, parent:, **attributes)
        .tap { _1.parts.create!(name: "body", content: body) }
  end

  def settings(values) = values.each { |key, value| Radiant::Config[key] = value }

  def user(login, **roles)
    User.create!(name: login.capitalize, login:, email: "#{login}@example.nz", password: "password",
                 password_confirmation: "password", **roles)
  end

  def sign_in(user) = post("/admin/login", params: { username_or_email: user.login, password: "password" })
end
