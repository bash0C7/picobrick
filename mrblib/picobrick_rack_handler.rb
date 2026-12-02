# Rackup::Handler(サーバーの登録と検索)とRackup::Handler::Picobrick。
#
# `Rackup::Handler`はCRubyのrackup 2.xのうち、Sinatraの`run!`
# (`Rackup::Handler.pick(settings.server)`)が使う範囲。CRubyの`get`は未登録の名前を
# `rackup/handler/<name>`の遅延requireで探すが、PicoRubyのmrbgemには遅延requireが
# 無いので、登録済みのものだけを引く。
#
# `Rackup::Handler::Picobrick`は、picobrickのrequestをRack SPECのenvへ、appの返り値を
# picobrickのresponseへ橋渡しする。CRubyのPumaが`Rackup::Handler::Puma`を登録するのと
# 同じく、最後の行で自分を登録する。envとresponseの規則は`Picobrick::RackEnv`
# (picobrick_rack_env.rb)。形はCRubyのrackupのhandler(`run(app, **options) { |server| }`・
# `shutdown`)に合わせる。`::Picobrick::Server`は`run`を呼んだときに引く。
module Rackup
  module Handler
    HANDLERS = {}

    def self.register(name, klass)
      HANDLERS[name.to_s] = klass
    end

    def self.get(name)
      return nil if name.nil?

      HANDLERS[name.to_s]
    end

    # CRubyと同じく、どれも無ければLoadErrorを投げる
    def self.pick(names)
      list = names.is_a?(Array) ? names : [names]
      list.each do |name|
        handler = get(name)
        return handler if handler
      end
      raise LoadError, "Couldn't find handler for: #{list.join(', ')}."
    end

    class Picobrick
      RUNNING = {}

      def self.run(app, **options)
        adapter = new(app, (options[:Port] || 8080).to_i)
        server = ::Picobrick::Server.new(
          app: adapter,
          host: (options[:Host] || "127.0.0.1").to_s,
          port: (options[:Port] || 8080).to_i
        )
        RUNNING[:server] = server
        yield server if block_given?
        server.start
      end

      def self.shutdown
        server = RUNNING.delete(:server)
        server.shutdown if server
      end

      def initialize(app, port)
        @app = app
        @port = port
      end

      def call(request)
        env = ::Picobrick::RackEnv.build(meta_vars(request), input: ::Picobrick::RackEnv::Input.new(request.body))
        begin
          status, headers, body = @app.call(env)
          status, headers, content = ::Picobrick::RackEnv.normalize_response(env, status, headers, body)
        rescue StandardError => e
          ::Picobrick::RackEnv.run_response_finished(env, nil, nil, e)
          raise e
        end
        ::Picobrick::RackEnv.run_response_finished(env, status, headers, nil)
        [status, headers, content]
      end

      # picobrickのrequestを、CGI形式の変数にする。
      def meta_vars(request)
        host, given_port = request["host"].to_s.split(":", 2)
        vars = {
          "REQUEST_METHOD" => request.method.to_s,
          "PATH_INFO" => request.path.to_s,
          "QUERY_STRING" => request.query.to_s,
          "REQUEST_URI" => request.target.to_s,
          "SERVER_NAME" => host.to_s.empty? ? "127.0.0.1" : host.to_s,
          "SERVER_PORT" => (given_port || @port).to_s,
          "SERVER_PROTOCOL" => request.version.to_s,
          "SERVER_SOFTWARE" => "picobrick/#{::Picobrick::VERSION}"
        }
        vars["REMOTE_ADDR"] = request.remote_addr if request.remote_addr
        vars["CONTENT_TYPE"] = request["content-type"] if request["content-type"]
        vars["CONTENT_LENGTH"] = request["content-length"] if request["content-length"]
        request.headers.each do |name, value|
          next if name == "content-type" || name == "content-length"

          vars["HTTP_" + name.upcase.tr("-", "_")] = value
        end
        vars
      end
    end
  end
end

Rackup::Handler.register("picobrick", Rackup::Handler::Picobrick)
