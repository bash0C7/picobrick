require "fileutils"
require "rbconfig"

task default: :test

VENDOR_DIR = File.join(__dir__, "vendor")
PICORUBY_DIR = File.join(VENDOR_DIR, "picoruby")
VMS = {
  "picoruby" => {
    config: File.join(__dir__, "test", "build_config.rb"),
    bin: File.join(PICORUBY_DIR, "build", "picobrick-test", "bin", "picoruby")
  },
  "femtoruby" => {
    config: File.join(__dir__, "test", "femtoruby_build_config.rb"),
    bin: File.join(PICORUBY_DIR, "build", "picobrick-femtoruby-test", "bin", "femtoruby")
  }
}

task :clean do
  FileUtils.rm_rf(VENDOR_DIR)
end

task :checkout do
  unless File.directory?(File.join(PICORUBY_DIR, ".git"))
    FileUtils.mkdir_p(VENDOR_DIR)
    system("git", "clone", "--depth", "1", "https://github.com/picoruby/picoruby.git", PICORUBY_DIR, exception: true)
    Dir.chdir(PICORUBY_DIR) do
      system("git", "submodule", "update", "--init", "--depth", "1", "--recursive", exception: true)
    end
  end
end

VMS.each do |vm, paths|
  namespace :build do
    task vm => :checkout do
      Dir.chdir(PICORUBY_DIR) do
        system({ "MRUBY_CONFIG" => paths[:config] }, "rake", "all", exception: true)
      end
    end
  end

  namespace :test do
    task vm => "build:#{vm}" do
      picotest_lib = File.join(PICORUBY_DIR, "mrbgems", "picoruby-picotest", "mrblib")
      tmpdir = File.join(PICORUBY_DIR, "build", "picotest-#{vm}")
      FileUtils.mkdir_p(tmpdir)
      runner = <<~RUBY
        $LOAD_PATH.unshift #{picotest_lib.inspect}
        require "picotest"
        ENV["RUBY"] = #{paths[:bin].inspect}
        exit Picotest::Runner.new(#{File.join(__dir__, "test").inspect}, require_name: "picobrick", tmpdir: #{tmpdir.inspect}).run
      RUBY
      system(RbConfig.ruby, "-e", runner)
      abort "#{vm} test failed" unless $?.success?
    end
  end
end

task build: VMS.keys.map { |vm| "build:#{vm}" }
task test: VMS.keys.map { |vm| "test:#{vm}" }

task clean_test: [:clean, :test]
