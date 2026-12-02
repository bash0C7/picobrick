module Picobrick
  class CLI
    USAGE = "usage: picobrick [-o HOST] [-p PORT] [FILE]"

    module DSL
      private

      def run(app)
        Picobrick::CLI.app = app
      end
    end

    class << self
      attr_accessor :app
    end

    def self.run(argv)
      new.run(argv)
    end

    def run(argv)
      host = "127.0.0.1"
      port = 9292
      file = "config.ru"
      i = 0
      while i < argv.size
        arg = argv[i]
        if arg == "-o" || arg == "-p"
          value = argv[i + 1]
          return usage_error("#{arg} needs a value") if value.nil?

          if arg == "-o"
            host = value
          else
            port = value.to_i
          end
          i += 1
        elsif arg == "-h"
          puts USAGE
          return 0
        elsif arg == "-v"
          puts "picobrick #{VERSION}"
          return 0
        elsif arg.start_with?("-")
          return usage_error("invalid option: #{arg}")
        else
          file = arg
        end
        i += 1
      end
      serve(file, host, port)
    end

    private

    def usage_error(message)
      $stderr.puts "picobrick: #{message}"
      $stderr.puts USAGE
      1
    end

    def serve(file, host, port)
      unless File.exist?(file)
        $stderr.puts "picobrick: no such file: #{file}"
        return 1
      end
      Object.include(DSL)
      CLI.app = nil
      load(File.expand_path(file))
      app = CLI.app
      if app.nil?
        $stderr.puts "picobrick: #{file} did not call run"
        return 1
      end
      Rackup::Handler::Picobrick.run(app, Host: host, Port: port) do |_server|
        $stderr.puts "picobrick #{VERSION} on http://#{host}:#{port}"
      end
      0
    rescue StandardError, ScriptError => e
      $stderr.puts "picobrick: #{e.class}: #{e.message}"
      1
    end
  end
end
