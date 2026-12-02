class PicobrickCLITest < Picotest::Test
  PORT = 18_897
  DIR = "/tmp"

  def setup
    skip "the picobrick command is built for PicoRuby only" if femtoruby?
  end

  def write(name, source)
    path = "#{DIR}/#{name}"
    File.open(path, "w") { |f| f.write(source) }
    path
  end

  def test_version
    assert_equal(0, Picobrick::CLI.run(["-v"]))
  end

  def test_invalid_option
    assert_equal(1, Picobrick::CLI.run(["-x"]))
  end

  def test_missing_value
    assert_equal(1, Picobrick::CLI.run(["-p"]))
  end

  def test_missing_file
    assert_equal(1, Picobrick::CLI.run(["#{DIR}/picobrick_cli_test_none.ru"]))
  end

  def test_file_without_run
    assert_equal(1, Picobrick::CLI.run([write("picobrick_cli_test_norun.ru", "x = 1\n")]))
  end

  def test_config_ru_is_served
    path = write("picobrick_cli_test.ru", "run ->(env) { [200, {}, [\"cli \" + env['PATH_INFO']]] }\n")
    Task.new { Picobrick::CLI.run(["-p", PORT.to_s, path]) }
    socket = nil
    20.times do
      sleep_ms 50
      begin
        socket = TCPSocket.new("127.0.0.1", PORT)
        break
      rescue StandardError
        socket = nil
      end
    end
    socket.read_timeout_ms = 5000
    socket.write("GET /ok HTTP/1.1\r\nConnection: close\r\n\r\n")
    response = socket.read
    socket.close
    Rackup::Handler::Picobrick.shutdown
    assert(response.start_with?("HTTP/1.1 200 OK\r\n"))
    assert(response.end_with?("\r\n\r\ncli /ok"))
  end
end
