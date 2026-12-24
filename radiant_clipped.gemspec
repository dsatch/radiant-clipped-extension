require_relative "lib/radiant_clipped/version"

Gem::Specification.new do |spec|
  spec.name        = "radiant_clipped"
  spec.version     = RadiantClipped::VERSION
  spec.authors     = [ "Keith Bingman", "William Ross", "Benny Degezelle", "John W. Long", "Dean Satchell" ]
  spec.homepage    = "https://github.com/dsatch/radiant-clipped-extension"
  spec.summary     = "Asset management for Radiant CMS."
  spec.description = "Images and other files for Radiant pages, on Rails 8 with Active Storage."
  spec.license     = "MIT"

  spec.required_ruby_version = ">= 3.3"

  spec.metadata["homepage_uri"]    = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage

  # Makes the thumbnails, with libvips, which must be installed on the
  # server (brew install vips, apt install libvips42).
  spec.add_dependency "image_processing", "~> 1.14"
  spec.add_dependency "ruby-vips", "~> 2.1"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db}/**/*", "lib/radiant_clipped.rb", "lib/radiant_clipped/**/*", "lib/tasks/**/*", "LICENSE", "README.md"]
  end
end
