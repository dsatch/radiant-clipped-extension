module RadiantClipped
  # The config table, without Radiant::Config's validation and cache.
  class ConfigRow < ::ActiveRecord::Base
    self.table_name = "config"
  end
end
