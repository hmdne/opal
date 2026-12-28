describe 'Guarded sends' do
  it 'evaluates the receiver and arguments once in order, even on fallback' do
    log = []
    obj = Object.new
    def obj.send(name, value)
      [name, value]
    end

    record = ->(value) { log << value; value }
    record.call(obj).send(record.call(:missing), record.call(7)).should == [:missing, 7]
    log.should == [obj, :missing, 7]
    nil&.send(record.call(:missing)).should == nil
    log.should == [obj, :missing, 7]
  end

  it 'checks for overrides at each invocation and resolves the target after argument evaluation' do
    obj = Object.new
    def obj.price(value)
      value
    end

    read = -> { obj.send(:price, 5) }
    read.call.should == 5
    change = -> { obj.define_singleton_method(:price) { |value| value * 2 }; 6 }
    obj.send(:price, change.call).should == 12
    obj.define_singleton_method(:send) { |name, value| [name, value] }
    read.call.should == [:price, 5]
    obj.__send__(:price, 5).should == 10
  end

  it 'preserves method_missing, non-identifier names and invalid argument errors' do
    obj = Object.new
    def obj.method_missing(name, *args)
      [name, args]
    end

    obj.__send__('not a method', 1, 2).should == [:'not a method', [1, 2]]
    [3].send(:[], 0).should == 3
    -> { obj.send(1) }.should raise_error(TypeError)
  end
end

describe 'Guarded array iteration' do
  it 'respects an override even when the receiver is known to be a rest array' do
    def map_items(*items)
      items.define_singleton_method(:map) { |&block| block.call(7) }
      items.map { |i| i * 2 }
    end

    map_items(1, 2).should == 14
  end

  it 'checks each receiver for overrides and passes the same block on fallback' do
    values = [1, 2]
    offset = 3
    read = ->(items) { items.map { |item| item + offset } }
    read.call(values).should == [4, 5]
    def values.map(&block)
      [block.arity, block.call(10)]
    end
    read.call(values).should == [1, 13]
    read.call(1..2).should == [4, 5]
    read.call([3]).should == [6]
  end

  it 'observes mutations and returns the original receiver from each' do
    values = [1, 2]
    values.collect { |v| values << 3 if v == 1; v * 2 }.should == [2, 4, 6]
    seen = []
    result = values.each do |value|
      seen << value
      values.pop if value == 1
    end
    seen.should == [1, 2]
    result.should equal(values)
  end

  it 'preserves block control flow, lexical self, and array arguments' do
    [[1, 2]].map { |pair| [self, pair] }.should == [[self, [1, 2]]]
    [[1, 2]].map { |first,| first }.should == [1]
    [1, 2].map { |n| next :skip if n == 1; n }.should == [:skip, 2]
    [1, 2].each { |n| break n if n == 2 }.should == 2
    nil&.map { |n| raise n }.should == nil
  end
end

describe 'Guarded catch' do
  it 'evaluates the tag and block only once and catches across unrelated tags' do
    seen = []
    tag = -> { seen << :tag; :outer }
    value = catch(tag.call) do |outer|
      catch(:inner) do
        seen << outer
        throw outer, 42
      end
    end
    value.should == 42
    seen.should == [:tag, :outer]
  end

  it 'preserves the current exception and propagates other exits' do
    begin
      raise 'outer'
    rescue RuntimeError => original
      catch(:done) { throw :done, 1 }.should == 1
      $!.should equal(original)
    end
    catch(:stop) { break 2 }.should == 2
    -> { catch(:stop) { raise 'inner' } }.should raise_error(RuntimeError, 'inner')
  end

  it 'calls an override with the original receiver, tag and block' do
    obj = Object.new
    def obj.catch(tag, &block)
      [tag, block.call(:override)]
    end

    obj.catch(:tag) { |value| [value, self] }.should == [:tag, [:override, self]]
  end
end
