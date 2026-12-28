# backtick_javascript: true

describe 'Forwarding a rest parameter' do
  it 'gives the callee its own rest array and preserves the original through method_missing' do
    receiver = Object.new
    def receiver.method_missing(name, *values)
      [name, values.clear]
    end

    def receiver.forward(*items)
      [missing(*items), items]
    end

    receiver.forward(1, false, nil).should == [[:missing, []], [1, false, nil]]
  end

  it 'copies the arguments before evaluating a block pass' do
    receiver = Object.new
    def receiver.clear_and_return_block(items)
      items.clear
      proc { |*values| values }
    end

    def receiver.forward(*items)
      yield_values(*items, &clear_and_return_block(items))
    end

    def receiver.yield_values(*values)
      yield(*values)
    end

    receiver.forward(1, 2).should == [1, 2]
  end
end

describe 'Yielding a splatted argument list' do
  it 'uses the block parameters to decide whether to destructure a single array' do
    receiver = Object.new
    def receiver.forward(items)
      yield(*items)
    end

    [[], [false], [nil, false], [1, 2, 3], [1, 2, 3, 4]].each do |items|
      receiver.forward(items) { |*values| values }.should == items
      receiver.forward([items]) { |value| value }.should equal(items)
      receiver.forward([items]) { |a, b, c| [a, b, c] }.should == [items[0], items[1], items[2]]
    end
  end
end

describe 'A leading array splat' do
  it 'returns a mutable copy when to_a returns a frozen array' do
    source = [1, 2].freeze
    value = Object.new
    value.define_singleton_method(:to_a) { source }

    copy = [*value]
    copy << 3
    copy.should == [1, 2, 3]
    source.should == [1, 2]
  end

  it 'copies the result of to_a before evaluating later elements' do
    source = [1, 2]
    value = Object.new
    value.define_singleton_method(:to_a) { source }

    [*value, *source.clear].should == [1, 2]
  end
end

describe 'A splat in multiple assignment' do
  it 'coerces once, keeps false and nil, and gives the rest its own array' do
    calls = 0
    value = Object.new
    value.define_singleton_method(:to_a) { calls += 1; [false, 2, nil, nil].freeze }

    a, *middle, b, c = *value
    middle << 3
    [a, middle, b, c, calls].should == [false, [2, 3], nil, nil, 1]
  end

  it 'takes a snapshot before a writer mutates the source' do
    items = [1, 2]
    writer = Object.new
    writer.define_singleton_method(:first=) { |_| items.clear }
    writer.first, second = *items
    second.should == 2
  end

  it 'returns a fresh array when the assignment is an expression' do
    items = [1, 2].freeze
    result = (a, b = *items)
    result << 3
    result.should == [a, b, 3]
  end
end

describe 'A splat after other elements' do
  it 'preserves empty splats and nested elements across successive appends' do
    item = [1, 2]
    source = [false, nil, item]
    result = [0, *source, *[], *source, 3]
    result.should == [0, false, nil, item, false, nil, item, 3]
    result[6].should equal(item)
  end

  it 'raises the native error when the prefix and splat exceed the array length limit' do
    prefix = []
    `prefix.length = 0xfffffffe`
    -> { `Opal.append_splat(prefix, [1, 2])`; nil }.should raise_error(Exception) { |error|
      `error instanceof RangeError`.should == true
    }
  end

  it 'copies the elements before evaluating the next argument' do
    source = [1, 2]
    value = Object.new
    value.define_singleton_method(:to_a) { source }
    collect = ->(*args) { args }

    collect.call(0, *value, *source.clear, 3).should == [0, 1, 2, 3]
  end

  it 'appends only to the new array when a splat returns a frozen array' do
    source = [1, 2].freeze
    value = Object.new
    value.define_singleton_method(:to_a) { source }

    [*value, *value, 3, *source].should == [1, 2, 1, 2, 3, 1, 2]
    source.should == [1, 2]
  end
end
