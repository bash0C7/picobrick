# picobrick: PicoRubyの開発用HTTPサーバー。既存のサーバーの互換は目指さず、
# 今必要なこと(HTTP/1.1の読み書き・keep-alive・
# 接続ごとのTaskで1本の遅い接続が他を止めないこと)だけを満たす。
# Rackのappを動かすhandler(`Rackup::Handler::Picobrick`)、Rack SPECどおりにenvを作り
# responseを整える部品(`Picobrick::RackEnv`)、handlerの登録先(`Rackup::Handler`)も持つ。
#
MRuby::Gem::Specification.new("picoruby-picobrick") do |spec|
  spec.license = "MIT"
  spec.author = "bash0C7"
  spec.summary = "picobrick: a small development HTTP server for PicoRuby"
  spec.require_name = "picobrick"
  spec.add_dependency "picoruby-socket"    # TCPServer・TCPSocket
  spec.add_dependency "picoruby-machine"   # $stderr

  if build.picoruby?
    # PicoRubyはmrubyのcore gemをpicoruby-mrubyの下に持つ
    mruby_gems = File.join(MRUBY_ROOT, "mrbgems", "picoruby-mruby", "lib", "mruby", "mrbgems")
    spec.add_dependency "mruby-task", gemdir: File.join(mruby_gems, "mruby-task")              # Task・sleep_ms
    spec.add_dependency "mruby-string-ext", gemdir: File.join(mruby_gems, "mruby-string-ext")  # start_with?・strip・tr・<<
    spec.add_dependency "mruby-object-ext", gemdir: File.join(mruby_gems, "mruby-object-ext")  # nil.to_i
  end
end
