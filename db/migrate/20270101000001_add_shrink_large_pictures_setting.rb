# Turns on a setting added since the extension was installed. A tick-box
# with nothing stored is read as off, and Radiant stores a blank for it if
# the settings page is opened before this has run.
class AddShrinkLargePicturesSetting < ActiveRecord::Migration[8.0]
  def up
    RadiantClipped::Settings.store_defaults
    RadiantClipped::ConfigRow.where(key: "assets.shrink_large_pictures?", value: [nil, ""]).update_all(value: "true")
  end

  def down = nil
end
