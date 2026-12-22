require "rake/testtask"

Rake::TestTask.new(:test) do |t|
  t.libs << "test" << "lib"
  t.pattern = "test/{radiant_clipped,rails}/**/*_test.rb"
  t.warning = false
end

task default: :test
