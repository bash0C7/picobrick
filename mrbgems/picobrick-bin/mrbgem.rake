MRuby::Gem::Specification.new("picobrick-bin") do |spec|
  spec.license = "MIT"
  spec.author = "bash0C7"
  spec.summary = "picobrick command"

  spec.add_dependency "mruby-compiler"
  spec.add_dependency "picoruby-mruby"
  spec.add_dependency "mruby-io", gemdir: File.join(MRUBY_ROOT, "mrbgems", "picoruby-mruby", "lib", "mruby", "mrbgems", "mruby-io")
  spec.add_dependency "picoruby-require"
  spec.add_dependency "picoruby-picobrick", gemdir: File.expand_path("../..", dir)

  build.bins << "picobrick"

  picobrick_src = "#{dir}/tools/picobrick/picobrick.c"
  bin_obj = objfile(picobrick_src.pathmap("#{build_dir}/tools/picobrick/%n"))

  file bin_obj => ["#{MRUBY_ROOT}/include/picoruby.h", picobrick_src] do
    cc.run bin_obj, picobrick_src
  end

  file exefile("#{build.build_dir}/bin/picobrick") => [bin_obj, build.libmruby_static] do |f|
    build.linker.run f.name, f.prerequisites
  end
end
