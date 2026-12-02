# picobrick

A small development HTTP server for [PicoRuby](https://github.com/picoruby/picoruby),
with a `picobrick` command that serves a Rack app from a `config.ru`.

- reads an HTTP/1.1 request line, headers, and a `Content-Length` body (a
  chunked body gets 411)
- writes a status line, headers, and body with `content-length`, honoring
  keep-alive or close
- runs each connection on its own [`Task`](https://github.com/picoruby/picoruby),
  so one slow or silent connection never blocks the others
- runs a Rack app (`call(env)` returning `[status, headers, body]`) through
  `Rackup::Handler::Picobrick`, the handler Sinatra's `run!` picks

picobrick needs a PicoRuby build with the mruby VM (`conf.picoruby`), not
FemtoRuby (mruby/c).

## Installation

PicoRuby has no runtime gem installer: picobrick is built into the VM from
your build config. Pick one of these lines.

```ruby
# the picobrick command, plus the library
conf.gem github: 'bash0C7/picobrick', branch: 'main', path: 'mrbgems/picobrick-bin'

# the library only (for your own script or firmware)
conf.gem github: 'bash0C7/picobrick', branch: 'main'
```

Then build PicoRuby as usual. With the first line, `picobrick` is built next
to `picoruby` in `build/<build name>/bin/` of your PicoRuby checkout.

The library depends on `picoruby-socket`, `picoruby-machine`, and
`mruby-task`; the command adds `mruby-compiler`, `mruby-io`, and
`picoruby-require`. All of them ship with PicoRuby and are pulled in by the
line above. Nothing needs to be `require`d at runtime.

## Usage

### The `picobrick` command

```ruby
# config.ru
run ->(env) { [200, { "content-type" => "text/plain" }, ["hello #{env['PATH_INFO']}\n"]] }
```

```sh
$ picobrick &
$ curl http://127.0.0.1:9292/world
hello /world
```

```
usage: picobrick [-o HOST] [-p PORT] [FILE]
```

| Option | Default | |
|---|---|---|
| `FILE` | `config.ru` | Ruby source or `mrbc`-compiled `.mrb`; it must call `run app` |
| `-o HOST` | `127.0.0.1` | `0.0.0.0` to accept connections from other hosts |
| `-p PORT` | `9292` | |
| `-v` / `-h` | | Version / usage |

The file supports `run` only (no `use` or `map`), and runs in the same VM,
so it can use only the Ruby and the gems built into it. To pass a `.mrb`,
compile it with the `mrbc` from the same build: `mrbc -o app.mrb config.ru`.
Ctrl-C stops the server.

### As a library

Run `Picobrick::Server` from your own script, with the `picoruby` (or your
firmware) built with picobrick: `picoruby app.rb`. Its app gets a
`Picobrick::Request` and returns `[status, headers, body_string]`:

```ruby
app = lambda do |request|
  [200, { "content-type" => "text/plain" }, "#{request.method} #{request.path}\n#{request.body}"]
end

Picobrick::Server.new(app: app, port: 8899).start
```

`start` blocks the Task that calls it. To keep a device loop running beside
the server, start it on a Task of its own (`read_sensor` stands for your
device code):

```ruby
state = { temperature: nil }
app = ->(request) { [200, { "content-type" => "text/plain" }, "temp=#{state[:temperature]}\n"] }

server = Picobrick::Server.new(app: app, host: "0.0.0.0", port: 8080)
Task.new { server.start }

loop do
  state[:temperature] = read_sensor
  sleep_ms 1000
end
```

| `Picobrick::Server.new` | Default | |
|---|---|---|
| `app:` | | `call(request) -> [status, headers, body_string]` |
| `host:` | `"127.0.0.1"` | |
| `port:` | `8080` | |
| `keep_alive_timeout:` | `5` | Seconds an idle keep-alive connection waits for its next request |
| `max_keep_alive_requests:` | `100` | |
| `request_timeout:` | `30` | Seconds to read one request |

| `Picobrick::Server` | |
|---|---|
| `#start` | Opens the listener and blocks the calling Task until `shutdown`; the accept loop and each connection run on Tasks of their own |
| `#shutdown` (alias `#stop`) | Closes the listener; in-flight connections finish on their own Tasks |
| `#running?` | `true` while the accept loop is live |
| `#status` | `:stopped`, `:running`, or `:stopping` |

### Rack handler and Sinatra

A Rack app runs through the handler, the same as any Rackup-registered
server:

```ruby
app = ->(env) { [200, { "content-type" => "text/plain" }, ["ok"]] }

Rackup::Handler.pick(["picobrick"]).run(app, Host: "127.0.0.1", Port: 8080) do |server|
  # server is the Picobrick::Server about to start
end
```

`run` blocks like `Picobrick::Server#start`; `Rackup::Handler::Picobrick.shutdown`
stops it from another Task. picobrick defines `Rackup::Handler.register(name, klass)`, `.get(name)`, and
`.pick(names)` (`LoadError` when none is registered) and registers itself as
`"picobrick"`.

For Sinatra, [picoruby-sinatra-covers](https://github.com/udzura/picoruby-sinatra-covers)
brings `Sinatra::Base` to PicoRuby, and
[picoruby-sinatra-self-hosted-server](https://github.com/bash0C7/picoruby-sinatra-self-hosted-server)
makes `App.run!` start picobrick.

## Rack env and response

The handler builds `env` and shapes the response as Rack 3.2's SPEC asks of
a server:

- CGI variables: `REQUEST_METHOD`, `SCRIPT_NAME` (`""`), `PATH_INFO`,
  `QUERY_STRING`, `REQUEST_URI`, `SERVER_NAME`, `SERVER_PORT`,
  `SERVER_PROTOCOL`, `SERVER_SOFTWARE`, `REMOTE_ADDR`, `CONTENT_TYPE`,
  `CONTENT_LENGTH`, and `HTTP_*` for every other header (repeated headers
  joined with `, `)
- `rack.url_scheme` (`http`), `rack.input` (the buffered body: `read`,
  `gets`, `each`, `rewind`, `close`), `rack.errors` (`$stderr`),
  `rack.response_finished`, `rack.hijack?` (`false`)
- response headers are lowercased; `rack.*` headers are not sent; an Array
  value is sent as one header line per element
- 1xx, 204, 205, and 304 responses are sent without a body,
  `content-type`, or `content-length`
- a HEAD response carries the GET `content-length` and no body
- the body's `each` is joined into one string, and `close` is always called
- `rack.response_finished` callbacks run in reverse order once the app
  returns, with the error when the app raised

Not supported: chunked request bodies, streaming bodies (`call`),
`rack.hijack`, early hints, protocol upgrades, and `config.ru` middleware
(`use`, `map`).

A request with a malformed request line or HTTP version gets 400;
`Picobrick::Error` (and its subclasses `BadRequest`, `LengthRequired`) carry
the status. An app that raises gets 500.

## Testing

```
rake test
```

Clones PicoRuby's latest master into `vendor/` on the first run, builds it
with `test/build_config.rb` (which builds in `mrbgems/picobrick-bin` and so
picobrick itself), and runs `test/` with
[picoruby-picotest](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-picotest).
`rake clean` removes
`vendor/`; `rake clean_test` runs both in sequence.

## License

MIT
