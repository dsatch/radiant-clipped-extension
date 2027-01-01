require "active_support/core_ext/string/inflections"
require "radiant/extension"
require "radiant_clipped/editor_forms"

module RadiantClipped
  # Clipped, Radiant's asset manager, as a Radiant extension (Rails engine):
  # the Assets tab, assets on the page form, and the r:asset tags. Files are
  # kept by Active Storage and served at the old addresses.
  class Engine < Rails::Engine
    include Radiant::Extension

    extension_name "Clipped"
    description    "Assets: images and other files for pages."
    version        RadiantClipped::VERSION
    url            "https://github.com/dsatch/radiant-clipped-extension"

    nav "Assets", after: "Content" do |tab|
      tab.add_item "All", "/admin/assets"
    end

    initializer "radiant_clipped.routes" do |app|
      app.routes.prepend do
        scope path: "admin", as: "admin", module: "radiant_clipped/admin" do
          resources :assets, except: :show do
            collection do
              get :refresh, action: :confirm_refresh
              post :regenerate
            end
            member do
              get :remove
              put :refresh
            end
          end
          resources :page_attachments, only: :new
        end
        get "system/assets/:id/:style/:filename", to: "radiant_clipped/files#show", format: false, as: :asset_file,
                                                  constraints: { id: /\d+/, filename: %r{[^/]+} }
      end
    end

    initializer "radiant_clipped.assets" do |app|
      app.config.assets.paths << root.join("app/javascript")
    end

    initializer "radiant_clipped.importmap", before: "importmap" do |app|
      app.config.importmap.paths << root.join("config/importmap.rb")
      app.config.importmap.cache_sweepers << root.join("app/javascript")
    end

    VIEWS = "radiant_clipped/admin".freeze
    ADMIN_REGIONS = [
      [:page, :edit, :form, "#{VIEWS}/pages/assets", { after: "edit_page_parts" }],
      [:page, :edit, :popups, "#{VIEWS}/pages/asset_popups", {}],
      [:configuration, :show, :config, "#{VIEWS}/configuration/show", {}],
      [:configuration, :edit, :form, "#{VIEWS}/configuration/edit", {}]
    ].freeze
    # The reader extension's messages, when it's installed: for CKEditor.
    MESSAGE_REGIONS = [[:message, :edit, :main, "#{VIEWS}/messages/assets", {}]].freeze

    # Where the extension reaches into Radiant: ::Page gains its assets and
    # the asset tags, and the page form and settings page show them.
    config.to_prepare do
      ::Page.include(PageAssets) unless ::Page < PageAssets
      ::Page.include(AssetTags) unless ::Page < AssetTags
      Settings.register
      Engine.add_admin_regions
      EditorForms.add
    end

    # The regions of the asset pages, for other extensions to add to:
    # admin.asset.edit.extended_metadata, for one.
    def self.add_asset_regions(admin)
      ::Radiant::AdminUI.class_eval do
        attr_accessor :asset
        alias_method :assets, :asset
      end
      admin.asset ||= OpenStruct.new.tap do |asset|
        asset.index = ::Radiant::AdminUI::RegionSet.new
        asset.new = asset.edit = ::Radiant::AdminUI::RegionSet.new
      end
    end

    def self.add_admin_regions(admin = ::Radiant::AdminUI.instance)
      add_asset_regions(admin)
      wanted = ADMIN_REGIONS
      if defined?(::RadiantReader::Regions)
        ::RadiantReader::Regions.install(admin)
        wanted += MESSAGE_REGIONS
      end
      wanted.each do |set, view, region, partial, options|
        regions = admin.public_send(set).public_send(view)
        regions.add(region, partial, options) unless regions[region].include?(partial)
      end
    end
  end
end
