namespace :radiant_clipped do
  desc "Bring in the old site's asset files: rake 'radiant_clipped:import_files[/path/to/old/public]'"
  task :import_files, [:public_folder] => :environment do |_task, args|
    abort "Give the old site's public folder." if args[:public_folder].blank?

    result = RadiantClipped::FileImport.new(args[:public_folder]).run
    puts "#{result.imported.size} files brought in, #{result.already} already here, #{result.missing.size} missing."
    result.missing.each { |asset| puts "Missing: asset #{asset.id}, #{asset.asset_file_name}" }
  end
end
