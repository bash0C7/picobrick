# Picobrick::Response。status line・header・bodyを書き出す。
#
# 書き込みの規則:
# 1. `File.read`で読んだバイナリは、UTF-8として見たときの文字数が`bytesize`より
#    小さくなることがある。`String#[](offset, len)`は文字offsetで切るので、
#    byte数で進めながら使うと途中からnilが返り、書き込みが進まなくなる。
#    切り出しは必ず`byteslice`で行う。
# 2. `BasicSocket#write`は内部で`send`を繰り返し、途中まで送ってから例外を
#    投げることがあり、どこまで送れたかが分からない。`send`を直接呼び、送れた
#    byte数でoffsetを進める。
# 3. RP2040(lwIP)の`send`は、送信バッファの空きが渡した長さより小さいと
#    `RuntimeError`を投げる(TCP_SND_BUFは8 * TCP_MSS)。1回に渡す長さを
#    TCP_MSSにし、例外は間を置いて`MAX_WRITE_RETRIES`回まで再試行する。
#    SIGPIPEを無視している(src/sigpipe.c)ので、相手が接続を切ったときも
#    `RuntimeError`になり、再試行が尽きたら投げ直す。
module Picobrick
  module Response
    CHUNK = 1460
    MAX_WRITE_RETRIES = 200
    WRITE_RETRY_INTERVAL_MS = 10
    # 書き出し側が決めるheader。appが渡しても捨てる
    OWN_HEADERS = %w[content-length connection transfer-encoding]

    # headersの値に`\n`があれば、同じ名前のheaderを複数行に分けて書く
    # (Rack 3の複数値。set-cookie等)。
    def self.head(status, headers, body_size, keep_alive)
      text = "HTTP/1.1 #{status} #{Picobrick.reason_phrase(status)}\r\n"
      headers.each do |name, value|
        key = name.to_s.downcase
        next if OWN_HEADERS.include?(key)

        value.to_s.split("\n").each { |v| text << "#{key}: #{v}\r\n" }
      end
      text << "content-length: #{body_size}\r\n" unless Picobrick.bodiless_status?(status)
      text << "connection: #{keep_alive ? 'keep-alive' : 'close'}\r\n\r\n"
      text
    end

    # HEADではContent-Lengthだけ本来の長さを書き、bodyは送らない。
    def self.write(socket, status, headers, body, keep_alive: false, head_only: false)
      body = Picobrick.bodiless_status?(status) ? "" : body.to_s
      safe_write(socket, head(status, headers, body.bytesize, keep_alive))
      safe_write(socket, body) unless head_only
    end

    def self.safe_write(socket, data)
      offset = 0
      offset += write_chunk(socket, data, offset) while offset < data.bytesize
    end

    def self.write_chunk(socket, data, offset)
      retries = 0
      while true
        begin
          return socket.send(data.byteslice(offset, CHUNK), 0)
        rescue RuntimeError => e
          retries += 1
          raise e if retries > MAX_WRITE_RETRIES

          sleep_ms WRITE_RETRY_INTERVAL_MS
        end
      end
    end
  end
end
