describe 'Array methods taking an element count' do
  [:first, :last, :pop, :shift].each do |method|
    it "does not truncate large counts to 32 bits in ##{method}" do
      array = [false, nil, 1]
      array.send(method, 2**32).should == [false, nil, 1]
      array.should == ([:pop, :shift].include?(method) ? [] : [false, nil, 1])
    end

    it "rejects a non-integer to_int result before copying elements in ##{method}" do
      count = Object.new
      def count.to_int
        1.5
      end
      array = [1, 2, 3]
      -> { array.send(method, count) }.should raise_error(TypeError)
      array.should == [1, 2, 3]
    end
  end

  [:pop, :shift].each do |method|
    it "honors a freeze during count conversion in ##{method}" do
      array = [1, 2, 3]
      count = Object.new
      count.define_singleton_method(:to_int) { array.freeze; 2 }
      -> { array.send(method, count) }.should raise_error(FrozenError)
      array.should == [1, 2, 3]
    end
  end

  it 'moves an overlapping tail without losing references to the receiver' do
    array = [nil, false, 1, 2]
    array << array
    array.shift(2).should == [nil, false]
    array.first(2).should == [1, 2]
    array.last(1).first.should equal(array)
    array.pop(2).last.should equal(array)
    array.should == [1]
  end
end
