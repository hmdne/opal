# frozen_string_literal: true

# From the repository root: bundle exec ruby benchmark/opal-compiler.rb
# Repeat without rebuilding: node-26 tmp/opal-compiler.js

require 'fileutils'
require 'json'
require 'open3'

ENV['OPAL_PREFORK_DISABLE'] = '1'
require 'opal'

# These eight files cover all 56 AST node types in v1.1.0's lib/opal/nodes.
inputs = %w[args/arity_check args/parameters call case definitions helpers literal yield].map do |name|
  path = "v1.1.0:lib/opal/nodes/#{name}.rb"
  source, status = Open3.capture2('git', 'show', path)
  abort "Cannot read #{path}. Fetch the v1.1.0 tag first." unless status.success?
  { name: name, source: source, expected: Opal.compile(source) }
end

# Rebuild from this checkout even when switching between adjacent commits.
compiler = Opal::Builder.new(cache: Opal::Cache::NullCache.new)
compiler.build('opal').build('opal-parser')
FileUtils.mkdir_p('tmp')
File.write('tmp/opal-compiler.js', compiler.to_s + <<~JS)
  const inputs = #{JSON.generate(inputs)};

  function compileInputs() {
    const start = performance.now();
    const output = inputs.map(input => Opal.compile(input.source));
    const elapsed = performance.now() - start;

    inputs.forEach(({name, expected}, i) => {
      if (output[i] !== expected) throw new Error(`Opal.compile differs from CRuby for ${name}.rb`);
    });
    return elapsed;
  }

  for (let i = 0; i < 5; i++) compileInputs();
  const samples = Array.from({length: 15}, compileInputs).sort((a, b) => a - b);
  const median = samples[Math.floor(samples.length / 2)];
  console.log(`opal-compiler (Node ${process.version}): median ${median.toFixed(2)} ms`);
  console.log(`Samples (ms): ${samples.map(ms => ms.toFixed(2)).join(' ')}`);
JS

exec 'node-26', 'tmp/opal-compiler.js'
