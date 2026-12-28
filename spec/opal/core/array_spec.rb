describe 'Array#hash' do
  it 'hashes a shared child on every visit' do
    item = mock('item')
    item.should_receive(:hash).twice.and_return(42)
    child = [item]
    [child, child].hash
  end

  it 'forgets a child that raised even when the parent is still being hashed' do
    item = Object.new
    def item.hash
      raise 'first visit' unless @visited
      42
    ensure
      @visited = true
    end
    child = [item]
    parent = Object.new
    parent.define_singleton_method(:hash) do
      begin
        child.hash
      rescue RuntimeError
        child.hash
      end
    end
    [parent].hash.should == [child].hash
  end
end

describe 'Array#flatten' do
  it 'checks a coerced depth before visiting elements' do
    depth = Object.new
    def depth.to_int
      1.5
    end
    array = [[1], 2]
    -> { array.flatten(depth) }.should raise_error(TypeError)
    -> { array.flatten!(depth) }.should raise_error(TypeError)
    array.should == [[1], 2]
  end

  it 'detects a cycle introduced by the first array conversion' do
    item = Object.new
    array = [1, item]
    item.define_singleton_method(:to_ary) { array }
    -> { array.flatten }.should raise_error(ArgumentError)
    array.flatten(1).should == [1, 1, item]
  end

  it 'allows cycles up to a finite depth and detects nested cycles without a limit' do
    a = [1]
    b = [2, a]
    a << b
    a.flatten(0).last.should equal(b)
    a.flatten(2).should == [1, 2, 1, b]
    -> { [a].flatten(nil) }.should raise_error(ArgumentError)
    -> { [a].flatten }.should raise_error(ArgumentError)
    -> { [a].flatten(-1) }.should raise_error(ArgumentError)
  end

  it 'accepts shared children and deeply nested inputs' do
    child = [1]
    20_000.times { child = [child] }
    [child, child].flatten.should == [1, 1]
  end

  it 'detects a cycle after revisiting a shared child in flatten!' do
    child = [1]
    parent = [child, [child]]
    parent << [parent]
    -> { parent.flatten! }.should raise_error(ArgumentError)
    parent.first.should equal(child)
    parent.last.first.should equal(parent)
  end

  it 'uses the contents of array subclasses directly' do
    subclass = Class.new(Array) do
      def to_a
        raise 'unexpected to_a'
      end

      def to_ary
        raise 'unexpected to_ary'
      end
    end
    [subclass[1, 2]].flatten.should == [1, 2]
  end

  it 'reports whether flatten! expanded an array even when the elements look unchanged' do
    a = []
    a << a
    a.flatten!(1).should equal(a)
    a.first.should equal(a)
    [Float::NAN].flatten!.should == nil
  end
end
