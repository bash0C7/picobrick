#include <signal.h>

/*
 * VM起動時にSIGPIPEを無視する。
 *
 * write()の相手が既に接続を切っていると、PicoRubyのPOSIXビルドは
 * SIGPIPEをデフォルト動作(プロセス終了)のまま受けてしまい、
 * Rubyのrescueでは一切捕まえられない。CRuby自身も起動時にSIGPIPEを無視し、
 * write()の失敗をシグナルによる強制終了でなくEPIPEに変えている。
 * self-hostするサーバーなら必ず要るので、picobrickが持つ。
 *
 * 無視されたSIGPIPEは、write(2)のsyscallレベルで-1・errno=EPIPEを返す
 * ようになるだけ。Ruby側の見え方(picoruby-socketの`send`が投げる
 * RuntimeError)はPicobrick::Responseの書き込みで扱う。
 */
static void
ignore_sigpipe(void)
{
#if defined(SIGPIPE)
  signal(SIGPIPE, SIG_IGN);
#endif
}

#if defined(PICORB_VM_MRUBY)

#include <mruby.h>

void
mrb_picoruby_picobrick_gem_init(mrb_state *mrb)
{
  (void)mrb;
  ignore_sigpipe();
}

void
mrb_picoruby_picobrick_gem_final(mrb_state *mrb)
{
  (void)mrb;
}

#elif defined(PICORB_VM_MRUBYC)

#include <mrubyc.h>

void
mrbc_picobrick_init(mrbc_vm *vm)
{
  (void)vm;
  ignore_sigpipe();
}

#endif
