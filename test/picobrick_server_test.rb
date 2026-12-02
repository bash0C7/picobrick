class PicobrickServerTest < Picotest::Test
  PORT = 18_899

  def setup
    skip "FemtoRuby cannot run the server in a Task beside the test" if femtoruby?
  end

  def start(app, **options)
    @server = Picobrick::Server.new(app: app, port: PORT, **options)
    server = @server
    Task.new { server.start }
    sleep_ms 10 until server.running?
  end

  def start_rack(app)
    started = []
    Task.new { Rackup::Handler.pick("picobrick").run(app, Port: PORT) { |server| started << server } }
    sleep_ms 10 until started[0] && started[0].running?
    @server = started[0]
  end

  def teardown
    server = @server
    return unless server

    server.shutdown
    sleep_ms 10 until server.status == :stopped
    @server = nil
  end

  def connect
    socket = TCPSocket.new("127.0.0.1", PORT)
    socket.read_timeout_ms = 5000
    socket
  end

  def read_response(socket)
    status = socket.gets.split(" ")[1].to_i
    headers = {}
    while (line = socket.gets) != "\r\n"
      name, value = line.split(":", 2)
      key = name.downcase
      value = value.strip
      headers[key] = headers[key] ? "#{headers[key]}\n#{value}" : value
    end
    length = headers["content-length"].to_i
    body = length > 0 ? socket.read(length) : ""
    [status, headers, body]
  end

  def request(text)
    socket = connect
    socket.write(text)
    response = read_response(socket)
    socket.close
    response
  end

  def echo_app
    lambda do |request|
      [200, { "content-type" => "text/plain" }, "#{request.method} #{request.path}\n#{request.body}"]
    end
  end

  def test_get_then_keep_alive_on_the_same_connection
    start(echo_app)
    socket = connect
    socket.write("GET /one HTTP/1.1\r\nHost: x\r\n\r\n")
    status, headers, body = read_response(socket)
    assert_equal(200, status)
    assert_equal("keep-alive", headers["connection"])
    assert_equal("GET /one\n", body)
    socket.write("GET /two HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
    status, headers, body = read_response(socket)
    assert_equal(200, status)
    assert_equal("close", headers["connection"])
    assert_equal("GET /two\n", body)
    socket.close
  end

  def test_post_body_reaches_the_app
    start(echo_app)
    _status, _headers, body = request("POST /echo HTTP/1.1\r\nContent-Length: 5\r\nConnection: close\r\n\r\nhello")
    assert_equal("POST /echo\nhello", body)
  end

  def test_head_sends_the_length_but_no_body
    start(echo_app)
    socket = connect
    socket.write("HEAD /x HTTP/1.1\r\n\r\n")
    status, headers, _body = read_response_head_only(socket)
    assert_equal(200, status)
    assert_equal("HEAD /x\n".bytesize.to_s, headers["content-length"])
    socket.write("GET /after HTTP/1.1\r\nConnection: close\r\n\r\n")
    status, _headers, body = read_response(socket)
    assert_equal(200, status)
    assert_equal("GET /after\n", body)
    socket.close
  end

  def read_response_head_only(socket)
    status = socket.gets.split(" ")[1].to_i
    headers = {}
    while (line = socket.gets) != "\r\n"
      name, value = line.split(":", 2)
      headers[name.downcase] = value.strip
    end
    [status, headers, nil]
  end

  def test_no_content_has_no_length_and_keeps_the_connection
    start(->(_request) { [204, {}, "ignored"] })
    socket = connect
    socket.write("GET / HTTP/1.1\r\n\r\n")
    status, headers, body = read_response(socket)
    assert_equal(204, status)
    assert_nil(headers["content-length"])
    assert_equal("", body)
    socket.write("GET / HTTP/1.1\r\nConnection: close\r\n\r\n")
    assert_equal(204, read_response(socket)[0])
    socket.close
  end

  def test_chunked_request_gets_411
    start(echo_app)
    status, _headers, _body = request("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n")
    assert_equal(411, status)
  end

  def test_bad_version_gets_400
    start(echo_app)
    status, _headers, _body = request("GET / XTTP/1.1\r\n\r\n")
    assert_equal(400, status)
  end

  def test_app_error_gets_500
    start(->(_request) { raise "boom" })
    status, _headers, _body = request("GET / HTTP/1.1\r\nConnection: close\r\n\r\n")
    assert_equal(500, status)
  end

  def test_a_silent_connection_does_not_block_another
    start(echo_app)
    silent = connect
    status, _headers, body = request("GET /other HTTP/1.1\r\nConnection: close\r\n\r\n")
    assert_equal(200, status)
    assert_equal("GET /other\n", body)
    silent.close
  end

  def test_a_large_body_arrives_whole
    data = "0123456789" * 10_000
    start(->(_request) { [200, {}, data] })
    _status, headers, body = request("GET / HTTP/1.1\r\nConnection: close\r\n\r\n")
    assert_equal(data.bytesize.to_s, headers["content-length"])
    assert_equal(data, body)
  end

  def test_a_client_gone_mid_response_does_not_stop_the_server
    big = "x" * 4_000_000
    start(->(request) { request.path == "/big" ? [200, {}, big] : [200, {}, "small"] })
    gone = connect
    gone.write("GET /big HTTP/1.1\r\n\r\n")
    gone.close
    sleep_ms 100
    _status, _headers, body = request("GET /small HTTP/1.1\r\nConnection: close\r\n\r\n")
    assert_equal("small", body)
  end

  def test_rack_app_through_the_handler
    finished = []
    app = lambda do |env|
      env["rack.response_finished"] << ->(_env, status, _headers, error) { finished << [status, error] }
      body = "#{env['REMOTE_ADDR']} #{env['SERVER_PROTOCOL']} #{env['HTTP_X_A']} #{env['rack.input'].read}"
      [201, { "content-type" => "text/plain", "set-cookie" => ["a=1", "b=2"], "rack.internal" => "x" }, [body]]
    end
    start_rack(app)
    status, headers, body = request("POST /r HTTP/1.1\r\nX-A: 1\r\nX-A: 2\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok")
    assert_equal(201, status)
    assert_equal("127.0.0.1 HTTP/1.1 1, 2 ok", body)
    assert_equal("a=1\nb=2", headers["set-cookie"])
    assert_nil(headers["rack.internal"])
    assert_equal([[201, nil]], finished)
  end
end
