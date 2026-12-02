# picobrick

A small HTTP/1.1 server for [PicoRuby](https://github.com/picoruby/picoruby).
Like `rackup` with WEBrick on CRuby, it serves the Rack app of a
`config.ru`, on a PC or from the shell of an R2P2 device such as a
Raspberry Pi Pico 2 W.

- reads an HTTP/1.1 request line, headers, and a `Content-Length` body
- writes a status line, headers, and body with `content-length`, honoring
  keep-alive or close
- runs each connection on its own `Task`, so one slow connection does not
  block the others
- runs a Rack app through `Rackup::Handler::Picobrick`, which Sinatra's
  `run!` picks

picobrick runs on PicoRuby's mruby VM (`conf.picoruby`), and on FemtoRuby
(mruby/c, `conf.femtoruby`) one connection at a time: see
[On FemtoRuby](#on-femtoruby).

## For WEBrick and Rack users

picobrick has WEBrick's connection and HTTP layers, without servlets or a
mount table: it calls one app. The Rack handler, which lives in the
`rackup` gem on CRuby, is part of picobrick.

| On CRuby | With picobrick |
|---|---|
| `gem install webrick` | `conf.gem` in a PicoRuby build config: gems are built into the VM |
| `rackup config.ru` | `picobrick config.ru` |
| `Rackup::Handler::WEBrick.run(app, Port: 9292)` | `Rackup::Handler::Picobrick.run(app, Port: 9292)` |
| `Rackup::Handler.pick(["webrick"])` | `Rackup::Handler.pick(["picobrick"])` |
| a Thread per connection | a `Task` per connection (mruby VM) |
| `use` and `map` in `config.ru` | `run` only |
| servlets, `FileHandler`, authentication, SSL | none |

## Installation

picobrick is built into the VM from a build config in your
[PicoRuby checkout](https://github.com/picoruby/picoruby). Add one of these
lines inside its `MRuby::Build` block.

```ruby
# the library line: Picobrick::Server, the Rack handler, and Picobrick::CLI
conf.gem github: 'bash0C7/picobrick', branch: 'main'

# the PC command line: the library, plus a `picobrick` executable
# (a POSIX build with the mruby VM only)
conf.gem github: 'bash0C7/picobrick', branch: 'main', path: 'mrbgems/picobrick-bin'
```

A build config for the `picobrick` command on a PC:

```ruby
# picobrick.rb
MRuby::Build.new("picobrick") do |conf|
  conf.toolchain :gcc
  conf.cc.defines << "PICORB_PLATFORM_POSIX"
  conf.cc.defines << "MRB_INT64"
  conf.cc.defines << "MRB_NO_BOXING"
  conf.cc.defines << "MRB_UTF8_STRING"
  conf.picoruby
  conf.linker.libraries << "ssl"
  conf.linker.libraries << "crypto"
  conf.gembox "mruby-posix"
  conf.gembox "minimum"
  conf.gembox "core"
  conf.gem github: 'bash0C7/picobrick', branch: 'main', path: 'mrbgems/picobrick-bin'
end
```

```sh
$ cd picoruby
$ MRUBY_CONFIG=/path/to/picobrick.rb rake all
$ ls build/picobrick/bin
mrbc  picobrick  picoruby
```

The executables are written to `build/<name given to MRuby::Build.new>/bin/`.

The gem's name is `picoruby-picobrick`: another gem depends on it with
`spec.add_dependency "picoruby-picobrick", github: "bash0C7/picobrick", branch: "main"`.

## Usage

### The `picobrick` command

```ruby
# config.ru
run ->(env) { [200, { "content-type" => "text/plain" }, ["hello #{env['PATH_INFO']}\n"]] }
```

```sh
$ build/picobrick/bin/picobrick &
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

The file supports `run` only: `use` or `map` stops the command with a
`NoMethodError`. It runs in the same VM, so it can use only the gems built
into it. To pass a `.mrb`,
compile it with the `mrbc` from the same build: `mrbc -o app.mrb config.ru`.
Ctrl-C stops the server.

### From the R2P2 shell

Add the library line to the build config of your R2P2 firmware, in your
PicoRuby checkout (`build_config/r2p2-picoruby-pico2_w.rb` for a Raspberry
Pi Pico 2 W), then build it there:

```sh
$ rake r2p2:picoruby:pico2_w:prod
```

The firmware is written to `build/r2p2/picoruby/pico2_w/prod/R2P2-PICORUBY-*.uf2`.
Flash it as any UF2: plug the board in with BOOTSEL held, and copy the
file to the drive that appears.

On the device, the shell runs a Ruby file in `/bin` as a command. Make
`/bin/picobrick` with these two lines, and put your `config.ru` on the
device too (it can use only the gems built into the firmware):

```ruby
require "picobrick"
Picobrick::CLI.run(ARGV)
```

Write the files with `vim` in the device's shell, or send them from the PC
with [picomodem](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-picomodem),
run in the PicoRuby checkout by a PC `picoruby` while the device shell waits
at its prompt:

```sh
$ picoruby mrbgems/picoruby-picomodem/tools/picomodem.rb -d <serial device> put picobrick /bin/picobrick
$ picoruby mrbgems/picoruby-picomodem/tools/picomodem.rb -d <serial device> put config.ru /home/config.ru
```

Then, in the device's shell, join a Wi-Fi network and start the server.
`nmcli` asks for the country code, the SSID, the password, and whether to
auto-connect, retry, and use the watchdog, and saves the answers;
`wifi_connect` joins the network, and `ifconfig` shows the device's address:

```
$> nmcli
$> wifi_connect
$> ifconfig
$> picobrick -o 0.0.0.0 -p 80 /home/config.ru
```

```sh
$ curl http://<device address>/world
hello /world
```

The Pico 2 W joins 2.4 GHz networks only, and a client reaches the device
only on a network that lets its clients talk to each other.

### As a library

`Picobrick::Server` serves an app that takes a `Picobrick::Request` and
returns `[status, headers, body_string]`, without Rack. Run your script with
a `picoruby` (or firmware) built with either line, such as the `picoruby` of
the PC build above:

```ruby
# app.rb
app = lambda do |request|
  [200, { "content-type" => "text/plain" }, "#{request.method} #{request.path}\n#{request.body}"]
end

Picobrick::Server.new(app: app, port: 8899).start
```

```sh
$ build/picobrick/bin/picoruby app.rb &
$ curl -d hi http://127.0.0.1:8899/echo
POST /echo
hi
```

| `Picobrick::Request` | |
|---|---|
| `#method`, `#target`, `#path`, `#query`, `#version` | From the request line: `"GET"`, `"/a?b=1"`, `"/a"`, `"b=1"` (or `nil`), `"HTTP/1.1"` |
| `#headers` | Hash with lowercased names; a repeated header is joined with `, ` |
| `#[](name)` | One header, by any case of its name |
| `#body` | The body String (`""` when none) |
| `#remote_addr` | The client's address |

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
| `#start` | Opens the listener and blocks the calling Task until `shutdown` |
| `#shutdown` (alias `#stop`) | Closes the listener; in-flight connections finish on their own Tasks |
| `#running?` | `true` while the accept loop is live |

### Rack handler and Sinatra

A Rack app (`call(env)` returning `[status, headers, body]`) runs through
the handler, the same as with any Rackup-registered server:

```ruby
app = ->(env) { [200, { "content-type" => "text/plain" }, ["ok"]] }

Rackup::Handler.pick(["picobrick"]).run(app, Host: "127.0.0.1", Port: 8080) do |server|
  # server is the Picobrick::Server about to start
end
```

`run` blocks like `Picobrick::Server#start`; `Rackup::Handler::Picobrick.shutdown`
stops it from another Task. Without `Host:` and `Port:`, it listens on
`127.0.0.1:8080`.

For Sinatra, [picoruby-sinatra-covers](https://github.com/udzura/picoruby-sinatra-covers)
brings `Sinatra::Base` to PicoRuby, and
[picoruby-sinatra-self-hosted-server](https://github.com/bash0C7/picoruby-sinatra-self-hosted-server)
makes `App.run!` start picobrick.

### On FemtoRuby

Build FemtoRuby (`conf.femtoruby`) with the library line.
`Picobrick::Server`, the Rack handler, and `Picobrick::CLI` run there. The
`picobrick` executable of the PC command line and Sinatra need the mruby VM.

On FemtoRuby:

- write `require "picobrick"` before using it (on the mruby VM, the same
  line does nothing)
- connections are handled one at a time, and every response is sent with
  `connection: close`
- `start` (and the handler's `run`) blocks the whole program: nothing else
  runs beside the server
- FemtoRuby has neither `lambda` nor `->`: write the app as an object with
  `call`, as below, or with `Proc.new`
- a String, and so a body, is at most 65535 bytes

```ruby
require "picobrick"

class App
  def call(request)
    [200, { "content-type" => "text/plain" }, "hello #{request.path}\n"]
  end
end

Picobrick::Server.new(app: App.new, host: "0.0.0.0", port: 8080).start
```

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

Not supported: chunked request bodies (answered with 411), streaming bodies
(a body that responds to `call`), `rack.hijack`, early hints, and protocol
upgrades.

A request with a malformed request line or HTTP version gets 400, and an
app that raises gets 500.

## Testing

For development of picobrick itself:

```
rake test
```

Clones PicoRuby's master into `vendor/` on the first run, builds it with
`test/build_config.rb` (mruby VM) and `test/femtoruby_build_config.rb`
(FemtoRuby), and runs `test/` on each with
[picoruby-picotest](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-picotest).
`rake test:picoruby` and `rake test:femtoruby` run one of them. `rake clean`
removes `vendor/`.

## License

MIT
