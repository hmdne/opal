require 'lib/spec_helper'
require 'support/match_helpers'

RSpec.describe Opal::Compiler do
  describe 'regexp' do
    it 'should escape regexp' do
      expect_compiled("%r{^/{4,}$}").to include('/^\/{4,}$/')
      expect_compiled('/\\\\"/').to include('/\\\\"/')
    end
  end

  describe 'instance variable assignments' do
    it 'checks for freezing after evaluating the value and keeps a named property store' do
      expect_compiled('@value = compute').to include('self.value = $deny_frozen_access(self, self.$compute())')
    end
  end

  describe 'default values' do
    it 'defaults missing variables and block arguments without storing on the receiver' do
      js = compiled('@rate; $total; proc { |item| item }')
      expect(js).to include('(self.rate ?? nil)', '$gvars.total ??= nil', 'item ??= nil')
      expect(js).not_to include('self.rate ??=')
    end

    it 'keeps prototype defaults for methods defined directly in a class' do
      js = compiled('class Item; def rate; @rate.to_i; end; end')
      expect(js).to include('$proto.rate = nil', 'return self.rate')
    end

    it 'keeps interpolated instance variables assignable in JavaScript' do
      js = compiled('`#{@rate} = #@total = 1`', backtick_javascript: true)
      expect(js).to include('self.rate = self.total = 1')
    end

    it 'keeps optional argument defaults lazy, including before a required argument' do
      js = compiled('def price(rate = get_rate); end; def buy(qty = count, id, tax: fee); end')
      expect(js).to include('rate ??= self.$get_rate()', 'qty ??= self.$count()',
                            'id = $post_args.shift() ?? nil', 'tax ??= self.$fee()')
    end
  end

  describe 'large array literals' do
    it 'packs runs and small integer deltas only when shorter than decimal text' do
      expect_compiled((1..100).to_a.inspect).to include('Opal.unpack_ints(')
      expect_compiled(([nil, nil, 0, 0] * 15).inspect).to include('Opal.large_array_unpack(')
    end

    it 'keeps mixed literals and out-of-range integers out of the integer decoder' do
      expect_compiled(([42] * 40 + [:word, 'text']).inspect).to include('Opal.large_array_unpack(')
      expect_compiled(([42] * 40 + [1_000_001]).inspect).not_to include('unpack')
    end
  end

  describe 'multiple assignment' do
    it 'unpacks a single splat directly into locals in statement position' do
      js = compiled('a, *middle, b = *items; a')
      expect(js).to include('$splat(self.$items())', '$a[0] ?? nil', '$slice(')
      expect(js).not_to include('$to_a(')
    end

    it 'keeps the snapshot for assignment results and effectful targets' do
      expect_compiled('a, b = *items').to include('$to_a(self.$items())')
      expect_compiled('x.a, b = *items; b').to include('$to_a(self.$items())')
      expect_compiled('(x, y), z = *items; z').to include('$to_a(self.$items())')
    end

    it 'only saves a separate to_ary input when the original value is needed' do
      expect_compiled('a, b = items; b').to include('$to_ary(self.$items())')
      expect_compiled('a, b = items').to include('$b = self.$items(), $a = $to_ary($b)')
    end
  end

  describe 'array splats' do
    it 'uses the copy from a leading splat directly' do
      expect_compiled('[*items]').to include('return $to_a(self.$items())')
      expect_compiled('[*items, 1]').to include('return $to_a(self.$items()).concat([1])')
    end

    it 'appends later splats directly to the new array or argument list' do
      expect_compiled('[1, 2, *items]').to include('return $append_splat([1, 2], self.$items())')
      expect_compiled('f(*a, *b, 3)').to include('$append_splat($to_a(self.$a()), self.$b()).concat([3])')
    end
  end

  describe 'ensure in return position' do
    it 'returns directly from the protected body and discards the cleanup value' do
      js = compiled('def read(skip); return 0 if skip; 1; ensure; self.busy = false; end')
      expect(js).to include('return 0', 'return 1', 'finally', "self['$busy='](false)")
      expect(js).not_to include('$thrower')
    end

    it 'returns the saved else value when a rescue has an else clause' do
      js = compiled('def read; work; rescue; 0; else; 1; ensure; cleanup; end')
      expect(js).to include('return (function()', 'return $rescue_else_result')
    end
  end

  describe 'requiring' do
    it 'calls #require' do
      expect_compiled("require 'pippo'").to include('self.$require("pippo")')
    end
  end

  describe 'requirable' do
    it 'executes the file' do
      expect_compiled("true").to include('(function(Opal) {')
      expect_compiled("true").to start_with('Opal.queue(function(Opal) {')
      expect_compiled("true").to end_with("});\n")
    end

    it 'puts the compiled into "Opal.modules"' do
      options = { :requirable => true, :file => "pippo" }
      expect_compiled("true", options).to include('Opal.modules["pippo"] = function(Opal) {')
      expect_compiled("true", options).to end_with("};\n")
    end
  end

  it "should compile simple ruby values" do
    expect_compiled("3.142").to include("return 3.142")
    expect_compiled("123e1").to include("return 1230")
    expect_compiled("123E+10").to include("return 1230000000000")
    expect_compiled("false").to include("return false")
    expect_compiled("true").to include("return true")
    expect_compiled("0;nil").to include("return nil") # NB: Empty nil return is compiled-out
  end

  it "should compile ruby strings" do
    expect_compiled('"hello world"').to include('return "hello world"')
    expect_compiled('"hello #{100}"').to include('"hello "', '100')
  end

  it "should compile ruby strings with escapes" do
    expect_compiled('"hello \e"').to include('\u001b')
    expect_compiled('"hello \e#{nil}"').to include('\u001b')
  end

  it "should compile ruby ranges" do
    expect_compiled('1..1').to include('$range(1, 1, false)')
    expect_compiled('1...1').to include('$range(1, 1, true)')
    expect_compiled('..1').to include('$range(nil, 1, false)')
    expect_compiled('...1').to include('$range(nil, 1, true)')
    expect_compiled('1..').to include('$range(1, nil, false)')
    expect_compiled('1...').to include('$range(1, nil, true)')
    # Following return Opal.range.$new instead of $range. Some also miss a space.
    expect_compiled('nil..1').to include('(nil, 1, false)')
    expect_compiled('nil...1').to include('(nil,1, true)')
    expect_compiled('"a"..nil').to include('("a", nil, false)')
    expect_compiled('"a"...nil').to include('("a",nil, true)')
    expect_compiled('..nil').to include('(nil, nil, false)')
    expect_compiled('...nil').to include('(nil,nil, true)')
  end

  it "should compile method calls" do
    expect_compiled("self.inspect").to include("$inspect()")
    expect_compiled("self.map { |a| a + 10 }").to include(".$map")
  end

  it 'invokes a method with just a literal block at the call site' do
    js = compiled('items.each_pair { |item| item }')
    expect(js).to include('$with_block(($a = self.$items()).$each_pair', '.call($a)')
    expect(js).not_to include('$send(')
  end

  it 'captures self directly when a block needs no other metadata' do
    js = compiled('items.each { |item| price(item) }')
    expect(js).to include('$capture(self, function', '.$$s ?? this')
    expect(js).not_to include('{$$s: self')
    expect_compiled('call { self }', enable_source_location: true).to include('{$$s: self, $$source_location:')
  end

  it 'uses send when evaluating arguments or converting an explicit block' do
    expect_compiled('a(a {}) { 1 }').to include("$send(self, 'a', [")
    expect_compiled('items.each(&block)').to include("$send(self.$items(), 'each', []")
  end

  describe 'guarded calls' do
    it 'checks the method but skips proven name, receiver and tag checks' do
      js = compiled(<<~RUBY)
        def prices(flag, *items)
          name = flag ? :price : "cost"
          send(name)
          items.map { |item| item.send(:price) }
          catch(0) { run }
        end
      RUBY
      expect(js).to include('$builtins.$send', '$builtins.$map', '$builtins.$catch', '$recv.$price')
      expect(js).not_to include('typeof $arg0', 'Array.isArray($recv)', 'Opal.truthy($arg0)')
    end

    it 'retains checks after conflicting writes and for false or nil tags' do
      js = compiled('name = :size; name = input if flag; send(name)')
      expect(js).to include('typeof $arg0')
      js = compiled('xs = []; f { xs = input }; xs.each { |x| x }')
      expect(js).to include('Array.isArray($recv)')
      %w[false nil input].each do |tag|
        expect_compiled("catch(#{tag}) { run }").to include('Opal.truthy($arg0)')
      end
    end

    it 'leaves boxed method names to the runtime without treating their bytes as identifiers' do
      expect_compiled('send("\xff")').to include('typeof $arg0', '[$jsid($arg0)]', '$str(')
    end

    it 'guards the send implementation and looks up the target at the call site' do
      expect_compiled('obj.send(:price, 2)').to include('$method === $builtins.$send', '$recv.$price', '$method.call(')
      expect_compiled('obj.__send__(name)').to include('$method === $builtins.$__send__', '$recv[$jsid($arg0)]')
    end

    it 'checks the array and method before invoking the original block directly' do
      %w[map collect each].each do |method|
        js = compiled("items.#{method} { |item| item.price }")
        expect(js).to include("$method === $builtins.$#{method} && Array.isArray($recv)",
                              '$block($recv[i])', 'return $with_block($method')
        expect(js).not_to include('$opts', '$apply_blockopts')
        expect(js.scan('self.$items()').size).to eq(1)
        expect(js.scan('item.$price()').size).to eq(1)
      end
    end

    it 'applies block metadata once before either guarded path can use it' do
      js = compiled('items.map { |item| price(item) }', enable_source_location: true)
      expect(js).to include('$apply_blockopts(function', '{$$s: self, $$source_location:')
      expect(js.scan('$apply_blockopts(').size).to eq(1)
      expect(js).not_to include('$opts')
    end

    it 'specializes tagged catch with zero or one plain block parameter' do
      ['{ run }', '{ |tag| run(tag) }'].each do |body|
        js = compiled("catch(key) #{body}")
        expect(js).to include('$method === $builtins.$catch', 'return $block($arg0);')
        expect(js.scan('self.$key()').size).to eq(1)
        expect(js.scan('self.$run(').size).to eq(1)
      end

      js = compiled('catch { run }; catch(tag, &block); catch(tag) { |a, b| run }; using M; catch(tag) { run }')
      expect(js).not_to include('$builtins')
    end

    it 'leaves other block shapes and refined methods to ordinary dispatch' do
      js = compiled(<<~RUBY)
        a.each; a.map(&:price); a.map(1) { |v| v }; a.map { 1 }
        a.map { |v,| v }; a.map { |(v)| v }; a.map { |v, w| v }
        a.map { |v=1| v }; a.map { |*v| v }
        using M; a.each { |v| v }
      RUBY
      expect(js).not_to include('$builtins')
      expect(js).to include('$refined_send(')
      expect(compiled('a.map { |v| v }', specialize_calls: false)).not_to include('$builtins')
    end

    it 'keeps normal dispatch for unsupported shapes and when disabled' do
      js = compiled('a.send; a.send(*args); a.send(:fetch, &block); a.send(:f) { 1 }; using M; a.send(:f)')
      expect(js).not_to include('$builtins')
      expect(js).to include('$refined_send(')
      expect(compiled('a.send(:f)', specialize_calls: false)).to include('self.$a().$send("f")')
    end
  end

  it 'invokes super directly when forwarding only local arguments and the incoming block' do
    js = compiled('def price(rate, units); super; end')
    expect(js).to include('$with_block($find_super(', "'$price', $yield).call(self, rate, units)")
    expect(js).not_to include('$send2(')
  end

  it 'keeps the super dispatcher for splats, keywords and replacement blocks' do
    expect_compiled('def price(*args); super; end').to include('$send2(')
    expect_compiled('def price(rate:); super; end').to include('$send2(')
    expect_compiled('def price(rate); super { rate }; end').to include('$send2(')
  end

  it "adds method missing stubs" do
    expect_compiled("self.puts 'hello'").to include("Opal.add_stubs('puts')")
  end

  it 'adds method missing stubs with operators' do
    expect_compiled("class Foo; end; Foo.new > 5").to include("Opal.add_stubs('>,new')")
  end

  it "should compile constant lookups" do
    expect_compiled("Object").to include("Object")
    expect_compiled("Array").to include("Array")
  end

  it "should compile undef calls" do
    expect_compiled("undef a").to include("$udef(self, '$' + \"a\")")
    expect_compiled("undef a,b").to match(/\$udef\(self, '\$' \+ "a"\);.*\$udef\(self, '\$' \+ "b"\);/m)
  end

  describe "method names" do
    it "generates a named function for method" do
      expect_compiled("def test_method; []; end").to include("function $$test_method()")
    end

    context "when function name is reserved" do
      it "generates a valid named function for method" do
        expect_compiled("def Array; []; end").to include("function $$Array()")
      end
    end

    context "when function name is not valid" do
      it "generates a name in a safe way" do
        expect_compiled("def test_method?; []; end").to include("function $test_method$ques$1()")
      end
    end
  end

  describe "debugger special method" do
    it "generates debugger keyword in javascript" do
      expect_compiled("debugger").to include("debugger")
      expect_compiled("debugger").to_not include("$debugger")
    end
  end

  describe "extracting __END__ content" do
    shared_examples "it extracts __END__" do |source, expected_eof_content|
      it "extracts #{expected_eof_content.inspect} from #{source.inspect}" do
        compiler = Opal::Compiler.new(source)
        compiler.parse
        expect(compiler.eof_content).to eq(expected_eof_content)
      end
    end

    include_examples "it extracts __END__", "code", nil
    include_examples "it extracts __END__", "code\n__END_", nil
    include_examples "it extracts __END__", "code\n__END__", ""
    include_examples "it extracts __END__", "code\n\n\n__END__", ""
    include_examples "it extracts __END__", "code\n__END__data", nil
    include_examples "it extracts __END__", "code\n__END__\ndata", "data"
    include_examples "it extracts __END__", "code\n__END__\nline1\nline2", "line1\nline2"
    include_examples "it extracts __END__", "code\n__END__\nline1\nline2\n", "line1\nline2\n"
    include_examples "it extracts __END__", "code\n__END__\nline1\nline2\n", "line1\nline2\n"
    include_examples "it extracts __END__", "code\n __END__\ndata", nil
    include_examples "it extracts __END__", "\"multiline string\n__END__\nwith data separator\"\n__END__\ndata", "data"
  end

  describe "DATA special variable" do
    it "is not a special case unless __END__ part present in source" do
      expect_compiled("DATA").to include("DATA")
      expect_compiled("DATA\nMALFORMED__END__").to include("DATA")
      expect_compiled("DATA\n__END__").to_not include("DATA")
    end

    it "DATA gets compiled as a reference to special $__END__ variable" do
      expect_compiled("a = DATA\n__END__").to include("a = $__END__")
    end

    it "causes the compiler to create a reference to special __END__ variable" do
      expect_compiled("DATA\n__END__\nFord Perfect").to include("$__END__ = ")
    end

    it "does not create a reference to __END__ vairbale unless __END__ content present" do
      expect_compiled("DATA").to_not include("$__END__ = ")
    end
  end

  describe 'pre-processing require-ish methods' do
    describe '#require' do
      it 'parses and resolve #require argument' do
        compiler = compiler_for(%Q{require "#{__FILE__}"})
        expect(compiler.requires).to eq([__FILE__])
      end
    end

    describe '#load' do
      it 'parses and resolve #load argument' do
        compiler = compiler_for(%Q{load "#{__FILE__}"})
        expect(compiler.requires).to eq([__FILE__])
      end

      it 'parses and resolve #load argument when called on Kernel' do
        compiler = compiler_for(%Q{Kernel.load "#{__FILE__}"})
        expect(compiler.requires).to eq([__FILE__])
      end

      it 'parses and resolve #load argument when called on ::Kernel' do
        compiler = compiler_for(%Q{::Kernel.load "#{__FILE__}"})
        expect(compiler.requires).to eq([__FILE__])
      end

      it 'does not track #load called on an unrelated receiver' do
        compiler = compiler_for(%q{YAML.load("---\nfoo")})
        expect(compiler.requires).to eq([])
      end

      it 'does not track #load called on an unrelated receiver with a safe navigation operator' do
        compiler = compiler_for(%q{YAML&.load("---\nfoo")})
        expect(compiler.requires).to eq([])
      end

      it 'does not report a dynamic #load argument as a dynamic require' do
        expect_any_instance_of(Opal::Compiler).not_to receive(:error)
        expect_any_instance_of(Opal::Compiler).not_to receive(:warning)

        compiler = compiler_for('load some_path', dynamic_require_severity: :error)
        expect(compiler.requires).to eq([])
      end
    end

    describe '#autoload' do
      it 'parses and resolve second #autoload arguments in top scope' do
        compiler = compiler_for(%Q{autoload :Whatever, "#{__FILE__}"})
        expect(compiler.requires).to eq([__FILE__])
      end

      it 'parses and resolve second #autoload arguments' do
        compiler = compiler_for(%Q{class Foo; autoload :Whatever, "#{__FILE__}"; end})
        expect(compiler.requires).to eq([__FILE__])
      end
    end

    describe '#require_relative' do
      it 'parses and resolve #require_relative argument' do
        compiler = compiler_for(%Q{require_relative "./#{File.basename(__FILE__)}"}, file: __FILE__)
        expect(compiler.requires).to eq([__FILE__])
      end
    end

    describe '#require_tree' do
      require 'pathname'

      it 'parses and resolve #require argument' do
        file = Pathname(__FILE__).join('../fixtures/require_tree_test.rb')

        compiler = compiler_for(file.read)
        expect(compiler.required_trees).to eq(['../fixtures/required_tree_test'])
      end
    end
  end

  describe 'local type propagation' do
    it 'forwards a single known array without making an argument copy' do
      js = compiled(<<~RUBY)
        def direct(*items); sink(*items); end
        def middle(first, *items, last); copy = items; sink(*copy); end
        def literal(flag); list = flag ? [1] : []; sink(*list); end
      RUBY
      expect(js).to include("$send(self, 'sink', items)", "$send(self, 'sink', copy)", "$send(self, 'sink', list)")
      expect(js).not_to include('$to_a')
    end

    it 'keeps the argument snapshot when a later expression could change it' do
      expect_compiled('def f(*xs); g(*xs, xs.clear); end').to include('$to_a(xs)')
      expect_compiled('def f(*xs); g(*xs, &make_block(xs)); end').to include('$to_a(xs)')
      expect_compiled('def f(*xs); xs = other if flag; g(*xs); end').to include('$to_a(xs)')
      expect_compiled('def f(*xs); xs, y = other; g(*xs); end').to include('$to_a(xs)')
    end

    it 'reads a known array directly for destructuring but copies an escaping splat' do
      js = compiled('def f(*items); a, b = items; c, d = *items; [*items]; end')
      expect(js).not_to include('$to_ary', '$splat')
      expect(js).to include('return $to_a(items)')
    end

    it 'keeps numeric facts across loop iterations and agreeing branches' do
      js = compiled(<<~RUBY)
        def count(flag)
          i = 0
          sum = flag ? 1 : 2.5
          while i < 10
            sum += i * 2
            i += 1
          end
          sum
        end
      RUBY
      expect(js).to include('while ((i < 10))', 'sum = (sum + (i * 2))', 'i = (i + 1)')
      expect(js).not_to include('$rb_', 'Opal.add_stubs')
    end

    it 'tracks each read separately and forgets conflicting branch assignments' do
      js = compiled('n = 1; m = n + 2; n = other if flag; n + 2')
      expect(js).to include('m = (n + 2)', '$rb_plus(n, 2)')
    end

    it 'revisits loop reads when a type change takes several iterations to reach them' do
      js = compiled('x = 0; y = 1; while x < 5; x = y; y = other; end; x + 1')
      expect(js).to include('$truthy($rb_lt(x, 5))', '$rb_plus(x, 1)')
    end

    it 'keeps dispatch for captured, dynamically bound and refined variables' do
      ['f { n = other }', 'binding', 'eval(code)'].each do |change|
        expect_compiled("n = 1; #{change}; n + 2").to include('$rb_plus(n, 2)')
      end
      expect_compiled('using Mod; n = 1; n + 2').to include('$refined_send(')
      expect_compiled('n = 1; n + 2', inline_operators: false).to include("n['$+'](2)")
    end
  end

  describe 'truthy check' do
    context 'no parentheses' do
      context 'with operators' do
        it 'excludes nil check for primitives' do
          expect_compiled('foo = 42 if 2 > 3').to include('if ((2 > 3))')
          expect_compiled('foo = 42 if 2.5 > 3.5').to include('if ((2.5 > 3.5))')
          expect_compiled('foo = 42 if true > false').to include('if ($rb_gt(true, false))')
        end

        it 'adds nil check for strings' do
          expect_compiled('foo = 42 if "test" > "bar"').to include('if ($truthy($rb_gt("test", "bar")))')
        end

        it 'adds a nil check only for comparisons with unknown locals' do
          expect_compiled("bar = 4\nfoo = 42 if bar > 5").to include('if ((bar > 5))')
          expect_compiled("bar = get\nfoo = 42 if bar > 5").to include('if ($truthy($rb_gt(bar, 5)))')
        end

        it 'adds nil check for constants' do
          expect_compiled("foo = 42 if Test > 4").to include("if ($truthy($rb_gt($$('Test'), 4))) ")
        end

        it 'adds nil check for self' do
          expect_compiled("foo = 42 if self > 4").to include("if ($truthy($rb_gt(self, 4))) ")
        end

        it 'converts each == call inside if to an $eqeq wrapper, which does a truthy check' do
          expect_compiled('foo = 42 if 2 == 3').to include("if ($eqeq(2, 3))")
          expect_compiled('foo = 42 if 2.5 == 3.5').to include("if ($eqeq(2.5, 3.5))")
          expect_compiled('foo = 42 if true == false').to include("if ($eqeq(true, false))")
          expect_compiled('foo = 42 if "test" == "bar"').to include("if ($eqeq(\"test\", \"bar\"))")
          expect_compiled("bar = 4\nfoo = 42 if bar == 5").to include("if ($eqeq(bar, 5))")
          expect_compiled("foo = 42 if Test == 4").to include("if ($eqeq($$('Test'), 4))")
          expect_compiled("bar = 4\nfoo = 42 if bar == 5").to include("if ($eqeq(bar, 5))")
        end

        it "doesn't convert ==/=== calls to $eqeq(eq) wrappers outside of an if" do
          expect_compiled("bar == 5").not_to include("$eqeq(bar, 5)")
        end

        it 'converts each === call inside if to an $eqeqeq wrapper, which does a truthy check' do
          expect_compiled('foo = 42 if 2 === 3').to include("if ($eqeqeq(2, 3))")
          expect_compiled('foo = 42 if 2.5 === 3.5').to include("if ($eqeqeq(2.5, 3.5))")
          expect_compiled('foo = 42 if true === false').to include("if ($eqeqeq(true, false))")
          expect_compiled('foo = 42 if "test" === "bar"').to include("if ($eqeqeq(\"test\", \"bar\"))")
          expect_compiled("bar = 4\nfoo = 42 if bar === 5").to include("if ($eqeqeq(bar, 5))")
          expect_compiled("foo = 42 if Test === 4").to include("if ($eqeqeq($$('Test'), 4))")
          expect_compiled("bar = 4\nfoo = 42 if bar === 5").to include("if ($eqeqeq(bar, 5))")
        end
      end

      context 'without operators' do
        it 'adds nil check for primitives' do
          expect_compiled('foo = 42 if 2').to include('if ($truthy(2))')
          expect_compiled('foo = 42 if 2.5').to include('if ($truthy(2.5))')
          expect_compiled('foo = 42 if true').to include('if ($truthy(true))')
        end

        it 'adds nil check for boolean method calls' do
          expect_compiled('foo = 42 if true.something').to include('if ($truthy(true.$something()))')
        end

        it 'adds nil check for strings' do
          expect_compiled('foo = 42 if "test"').to include('if ($truthy("test"))')
        end

        it 'adds nil check for lvars' do
          expect_compiled("bar = 4\nfoo = 42 if bar").to include('if ($truthy(bar))')
        end

        it 'adds nil check for constants' do
          expect_compiled("foo = 42 if Test").to include("if ($truthy($$('Test')))")
        end
      end
    end

    context 'parentheses' do
      context 'with operators' do
        it 'adds nil check for strings' do
          expect_compiled('foo = 42 if ("test" > "bar")').to include('if ($truthy($rb_gt("test", "bar"))')
        end

        it 'adds nil check for lvars' do
          expect_compiled("bar = get\nfoo = 42 if (bar > 5)").to include('if ($truthy($rb_gt(bar, 5))')
        end

        it 'converts == expressions to $eqeq checks' do
          expect_compiled('foo = 42 if (2 == 3)').to include("if ($eqeq(2, 3))")
          expect_compiled('foo = 42 if (2.5 == 3.5)').to include("if ($eqeq(2.5, 3.5))")
          expect_compiled('foo = 42 if (true == false)').to include("if ($eqeq(true, false))")
          expect_compiled('foo = 42 if ("test" == "bar")').to include("if ($eqeq(\"test\", \"bar\")")
          expect_compiled("bar = 4\nfoo = 42 if (bar == 5)").to include("if ($eqeq(bar, 5))")
          expect_compiled("foo = 42 if (Test == 4)").to include("if ($eqeq($$('Test'), 4))")
        end
      end

      context 'without operators' do
        it 'adds nil check for primitives' do
          expect_compiled('foo = 42 if (2)').to include('if ($truthy(2)')
          expect_compiled('foo = 42 if (2.5)').to include('if ($truthy(2.5)')
          expect_compiled('foo = 42 if (true)').to include('if ($truthy(true)')
        end

        it 'adds nil check for boolean method calls' do
          expect_compiled('foo = 42 if (true.something)').to include('if ($truthy(true.$something())')
        end

        it 'adds nil check for strings' do
          expect_compiled('foo = 42 if ("test")').to include('if ($truthy("test")')
        end

        it 'adds nil check for lvars' do
          expect_compiled("bar = 4\nfoo = 42 if (bar)").to include('if ($truthy(bar)')
        end

        it 'adds nil check for constants' do
          expect_compiled("foo = 42 if (Test)").to include("if ($truthy($$('Test'))")
        end
      end
    end
  end

  describe 'Regexp flags' do
    it 'skips the unsupported ones' do
      expect_compiled("/foobar/nix").to include("/foobar/i")
    end
  end

  describe 'x-strings' do
    let(:compiler_options) { {backtick_javascript: true} }

    describe "escapes" do
      it "compiles the exscapes directly as appearing in x-strings" do
        expect_compiled('`"hello\nworld"`').to include('"hello\nworld"')
        expect_compiled('%x{"hello\nworld"}').to include('"hello\nworld"')
      end
    end

    describe 'semicolons handling' do
      def compiling(code, &block)
        compiler = Opal::Compiler.new(code)
        yield compiler
      end

      it "respects JS returns not doubling the trailing semicolon" do
        expect_compiled(%q{
          def foo
            `return bar(baz)`
          end
        }).to include("  return bar(baz);\n")

        expect_compiled(%q{
          def foo
            %x{return bar(baz)}
          end
        }).to include("  return bar(baz);\n")

        expect_compiled(%q{
          def foo
            %x{return bar(baz);}
          end
        }).to include("  return bar(baz);\n")

        expect_compiled(%q{
          def foo
            %x{
              return bar(baz)
            }
          end
        }).to include("  return bar(baz);\n")

        expect_compiled(%q{
          def foo
            %x{
              return bar(baz);
            }
          end
        }).to include("  return bar(baz);\n")

        expect_compiled(%q{
          def foo
            789
            `#{123 + bar} * 456;`
          end
        }).to include("  return $rb_plus(123, self.$bar()) * 456;\n")

        expect_compiled(%q{
          def foo
            789
            `#$bar * 456`
          end
        }).to include("  return $gvars.bar * 456;\n")

        expect_compiled(%q{
          def foo
            789
            `#@bar * 456`
          end
        }).to include("  return self.bar * 456;\n")

        expect_compiled(%q{
          def foo
            789
            `456 * #@bar`
          end
        }).to include("  return 456 * self.bar;\n")

        expect_compiled(%q{
          if `compare === nil`
            raise ArgumentError, "comparison of #{a.class} with #{b.class} failed"
          end
        }).to include("  if ($truthy(compare === nil)) {\n")

        expect_compiled(%q{
          def <<(count)
            count = Opal.coerce_to! count, Integer, :to_int
            `#{count} > 0 ? self << #{count} : self >> -#{count}`
          end
        }).to include("  return count > 0 ? self << count : self >> -count;\n")

        expect_compiled(%q{
          def self.exist? path
            path = path.path if path.respond_to? :path
            `return executeIOAction(function(){return __fs__.existsSync(#{path})})`
          end
        }).to include("  return executeIOAction(function(){return __fs__.existsSync(path)});\n")

        expect_compiled(%q{
          def self.exist? path
            path = path.path if path.respond_to? :path
            `executeIOAction(function(){return __fs__.existsSync(#{path})})`
          end
        }).to include("  return executeIOAction(function(){return __fs__.existsSync(path)});\n")

        expect_compiled(%q{
          def self.exist? path
            path = path.path if path.respond_to? :path
            `return executeIOAction(function(){return __fs__.existsSync(#{path})});`
          end
        }).to include("  return executeIOAction(function(){return __fs__.existsSync(path)});\n")

        expect_compiled(%q{
          def self.exist? path
            path = path.path if path.respond_to? :path
            `executeIOAction(function(){return __fs__.existsSync(#{path})});`
          end
        }).to include("  return executeIOAction(function(){return __fs__.existsSync(path)});\n")
      end

      it 'warns if a semicolon is used in a single line' do
        expect_number_of_warnings(%{a = `1;`}).to              eq(1)
        expect_number_of_warnings(%{a = `1;`; return}).to      eq(1)
        expect_number_of_warnings(%{a = `1;`}).to              eq(1)
        expect_number_of_warnings(%{a = ` 1; `}).to            eq(1)
        expect_number_of_warnings(%{a = %x{\n 1; \n}}).to      eq(1)
        expect_number_of_warnings(%{def foo; ` 1;  `; end}).to eq(1)
      end

      it 'does not warn for statements' do
        expect_number_of_warnings(%{`foo;`; return}).to        eq(0)
        expect_number_of_warnings(%{`foo;`; 123}).to           eq(0)
      end

      it 'does not warn for multiline x-strings' do
        expect_number_of_warnings(%{a = `1;\n2;`}).to          eq(0)
        expect_number_of_warnings(%{a = `1;\n2;3; `}).to       eq(0)
        expect_number_of_warnings(%{def foo;` 1;\n  `;end}).to eq(1)
      end
    end

    specify 'when empty' do
      expect_compiled(%q{
        %x{
        }
      }).to include("return nil\n")

      expect_compiled(%q{
        %x{}
      }).to include("return nil\n")

      expect_compiled(%q{
        `

        `
      }).to include("return nil\n")

      expect_compiled(%q{
        ``
      }).to include("return nil\n")
    end

    def expect_number_of_warnings(code, options = compiler_options)
      options = options.merge(eval: true)
      warnings_number = 0
      compiler = Opal::Compiler.new(code, options)
      allow(compiler).to receive(:warning) { warnings_number += 1 }
      compiler.compile
      expect(warnings_number)
    end
  end

  describe '#magic_comments' do
    def expect_magic_comments_for(*lines)
      expect(compiler_for(lines.join("\n")).magic_comments)
    end

    it 'extracts them in a hash' do
      expect_magic_comments_for("").to eq({})

      expect_magic_comments_for(
        "",
        "#     foo:true",
        "",
        "",
        "",
        "#bar : false",
        "#baz  :qux",
        "#biz  :boz",
        "baz",
      ).to eq(
        foo: true,
        bar: false,
        baz: "qux",
        biz: "boz"
      )

      expect_magic_comments_for(
        "#baz  :qux",
        "#biz  :boz",
        "",
        "baz",
      ).to eq(
        baz: "qux",
        biz: "boz"
      )

      expect_magic_comments_for(
        "#-*- baz  :qux-*-",
        "#   -*-biz  :boz   -*-   ",
      ).to eq(
        baz: "qux",
        biz: "boz"
      )
    end

    it 'accepts complex values' do
      expect_magic_comments_for("").to eq({})

      expect_magic_comments_for(
        "#baz:  qux,naz!",
        "#biz : boz?  ,bux,   []=",
        "#buz  :<<,+,!@",
      ).to eq(
        baz: "qux,naz!",
        biz: "boz?  ,bux,   []=",
        buz: "<<,+,!@",
      )
    end
  end

  describe 'magic encoding comment' do
    let(:diagnostics) { [] }

    around(:each) do |e|
      original_diagnostics_consumer = Opal::Parser.default_parser_class.diagnostics_consumer
      Opal::Parser.default_parser_class.diagnostics_consumer = ->(diagnostic) { diagnostics << diagnostic }
      e.run
      Opal::Parser.default_parser_class.diagnostics_consumer = original_diagnostics_consumer
    end

    let(:encoding_comment) { '' }
    let(:string) { '' }

    let(:file) do
      <<-RUBY
# encoding: #{encoding_comment}
"#{string}"
      RUBY
    end

    shared_examples 'it compiles the string as' do |expected|
      it "compiles the string as #{expected}" do
        expect_compiled(file).to include(expected)
      end
    end

    shared_examples 'it re-encodes the string using $force_encoding' do
      it 'it re-encodes the string using $force_encoding' do
        expect_compiled(file).to include("$force_encoding")
      end
    end

    shared_examples 'it does not re-encode the string using $force_encoding' do
      it 'it does not re-encode the string using $force_encoding' do
        expect_compiled(file).to_not include("$force_encoding")
      end
    end

    shared_examples 'it does not print any warnings' do
      it 'does not print any warnings' do
        compile(file)
        expect(diagnostics).to eq([])
      end
    end

    context 'utf-8 comment' do
      let(:encoding_comment) { 'utf-8' }

      context 'valid sequence' do
        let(:string) { 'λ' }

        include_examples 'it compiles the string as', 'λ'.inspect
        include_examples 'it does not re-encode the string using $force_encoding'
        include_examples 'it does not print any warnings'
      end

      context 'invalid sequence' do
        let(:string) { "\xFF" }

        it 'raises an error' do
          expect {
            compiled(file)
          }.to raise_error(EncodingError, 'invalid byte sequence in UTF-8')
        end
      end
    end

    context 'ascii-8bit comment' do
      let(:encoding_comment) { 'ascii-8bit' }

      context 'valid sequence' do
        let(:string) { "\xFF" }

        include_examples 'it compiles the string as', '$str("\xFF","ASCII-8BIT")'
        include_examples 'it does not print any warnings'
      end

      context 'unicode sequence' do
        let(:string) { 'λ' }
        encoded_string = 'λ'.force_encoding("ascii-8bit")

        include_examples 'it compiles the string as', "$str(#{encoded_string.inspect},\"ASCII-8BIT\")"
        include_examples 'it does not print any warnings'
      end
    end
  end

  describe 'a compilation error' do
    context 'at compile time' do
      it 'adds the file and line to the backtrace' do
        error = nil
        begin
          compiled('BEGIN {}', file: "#{File.basename(__FILE__)}/foobar.js.rb")
        rescue Opal::SyntaxError => syntax_error
          error = syntax_error
        end

        expect(error.backtrace[0]).to eq("#{File.basename(__FILE__)}/foobar.js.rb:in `BEGIN {}'")
        expect(compiler_backtrace(error)[0]).to match(/:in [`'](?:Opal::Compiler#)?error[`']$/)
        expect(compiler_backtrace(error)[-4]).to match(/:in [`']block in (?:Opal::Compiler#)?fragments[`']$/)
        expect(compiler_backtrace(error)[-1]).to match(/:in [`'](?:Opal::Compiler#)?compile[`']$/)
        expect(error.backtrace.size).to be > 1
      end
    end

    context 'at parse time' do
      it 'adds the file and line to the backtrace' do
        error = nil

        begin
          parsed('def foo', file: "#{File.basename(__FILE__)}/foobar.js.rb")
        rescue Opal::SyntaxError => syntax_error
          error = syntax_error
        end
        expect(error.backtrace[0]).to eq("#{File.basename(__FILE__)}/foobar.js.rb:1:in `def foo'")
        expect(compiler_backtrace(error)[0]).to match(/:in [`']block in (?:Opal::Compiler#)?parse[`']$/)
        expect(error.backtrace.size).to be > 1

        expect($diagnostic_messages.flatten).to eq([
          "#{File.basename(__FILE__)}/foobar.js.rb:1:8: error: unexpected token $end",
          "#{File.basename(__FILE__)}/foobar.js.rb:1: def foo",
          "#{File.basename(__FILE__)}/foobar.js.rb:1:        ",
        ])
      end
    end

    def compiler_backtrace(error)
      error.backtrace.grep(%r{lib/opal/compiler\.rb})
    end
  end

  describe '[regressions]' do
    it 'gives each flip-flop a file-wide name distinct from scope temporaries' do
      js = compiled('def pick(xs); xs&.select { |x| x if (a..b) || (c...d) }; end')
      expect(js.scan(/\$ff\$\d+\.\$\$ff/).uniq.size).to eq(2)
    end

    it 'accepts empty rescue within while loop' do
      # found running bm_vm1_rescue.rb
      # was raising: NoMethodError: undefined method `type' for nil:NilClass
      expect{
        compiled <<-RUBY
          while foo
            begin
            rescue
            end
          end
        RUBY
      }.not_to raise_error
    end

    it 'accepts a comment as the sole body of a for loop' do
      expect{
        compiled <<-RUBY
          for foo in bar
            #
          end
        RUBY
      }.not_to raise_error
    end
  end

  def compiler_options
    {}
  end

  def compiled(code, options = compiler_options)
    compiler = Opal::Compiler.new(code, options)
    @compiler_warnings = []
    allow(compiler).to receive(:warning) { |*args| @compiler_warnings << args }
    compiler.compile
  end

  def parsed(code, options = compiler_options)
    Opal::Compiler.new(code, options).parse
  end

  alias compile compiled

  def expect_compiled(code, options = compiler_options)
    expect(compiled(code, options))
  end

  def compiler_for(code, options = compiler_options)
    Opal::Compiler.new(code, options).tap(&:compile)
  end
end
