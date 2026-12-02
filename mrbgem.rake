# picobrick: PicoRubyの開発用HTTPサーバー。既存のサーバーの互換は目指さず、
# 今必要なこと(HTTP/1.1の読み書き・keep-alive・
# 接続ごとのTaskで1本の遅い接続が他を止めないこと)だけを満たす。
# Rackのappを動かすhandler(`Rackup::Handler::Picobrick`)、Rack SPECどおりにenvを作り
# responseを整える部品(`Picobrick::RackEnv`)、handlerの登録先(`Rackup::Handler`)も持つ。
#
MRuby::Gem::Specification.new("picobrick") do |spec|
  spec.license = "MIT"
  spec.author = "bash0C7"
  spec.summary = "picobrick: a small development HTTP server for PicoRuby"
  spec.add_dependency "picoruby-socket"    # TCPServer・TCPSocket
  spec.add_dependency "picoruby-machine"   # $stderr

  # PicoRubyはmrubyのcore gemをpicoruby-mrubyの下に持つ
  spec.add_dependency "mruby-task",        # Task・sleep_ms
                      gemdir: File.join(MRUBY_ROOT, "mrbgems", "picoruby-mruby", "lib", "mruby", "mrbgems", "mruby-task")
end
