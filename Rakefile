require "fileutils"
require "rbconfig"

task default: :test

VENDOR_DIR = File.join(__dir__, "vendor")
PICORUBY_DIR = File.join(VENDOR_DIR, "picoruby")
BUILD_CONFIG = File.join(__dir__, "test", "build_config.rb")
PICORUBY_BIN = File.join(PICORUBY_DIR, "build", "picobrick-test", "bin", "picoruby")

task :clean do
  FileUtils.rm_rf(VENDOR_DIR)
end

task :build do
  unless File.directory?(File.join(PICORUBY_DIR, ".git"))
    FileUtils.mkdir_p(VENDOR_DIR)
    system("git", "clone", "--depth", "1", "https://github.com/picoruby/picoruby.git", PICORUBY_DIR, exception: true)
    Dir.chdir(PICORUBY_DIR) do
      system("git", "submodule", "update", "--init", "--depth", "1", "--recursive", exception: true)
    end
  end
  Dir.chdir(PICORUBY_DIR) do
    system({ "MRUBY_CONFIG" => BUILD_CONFIG }, "rake", "all", exception: true)
  end
end

task test: :build do
  picotest_lib = File.join(PICORUBY_DIR, "mrbgems", "picoruby-picotest", "mrblib")
  runner = <<~RUBY
    $LOAD_PATH.unshift #{picotest_lib.inspect}
    require "picotest"
    ENV["RUBY"] = #{PICORUBY_BIN.inspect}
    exit Picotest::Runner.new(#{File.join(__dir__, "test").inspect}).run
  RUBY
  system(RbConfig.ruby, "-e", runner)
  abort "test failed" unless $?.success?
end

task clean_test: [:clean, :test]
