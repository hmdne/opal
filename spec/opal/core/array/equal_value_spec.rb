describe 'Array#==' do
  it 'checks for to_ary when the other object has no respond_to?' do
    object = BasicObject.new
    ([] == object).should == false
    def object.to_ary
      ::Kernel.raise 'to_ary should not be called'
    end
    def object.==(other)
      other.empty?
    end
    ([] == object).should == true
  end

  it 'compares shared subarrays independently at each position' do
    shared = [1]
    [shared, shared].should_not == [[1], [2]]
  end

  it 'breaks cycles only for a pair that is already being compared' do
    left = []
    left << left << 1
    right = []
    right << [right, 2] << 1
    left.should_not == right
  end

  it 'skips identical elements and calls overridden equality on distinct arrays' do
    item = []
    def item.==(_other)
      false
    end
    [item].should == [item]
    [item].should_not == [[]]
  end
end

describe 'Array#eql?' do
  it 'breaks cycles only for the same pair on the current path' do
    shared = [1]
    [shared, shared].eql?([[1], [2]]).should be_false
    recursive = []
    recursive << recursive
    recursive.eql?([false]).should be_false
    recursive.eql?([[recursive]]).should be_true
  end

  it 'respects nested overrides and compares array subclasses without calling to_a' do
    subclass = Class.new(Array) do
      def eql?(other)
        other == :yes ? 0 : nil
      end

      def to_a
        raise 'unexpected to_a'
      end
    end
    item = subclass.new
    [].eql?(item).should be_true
    [item].eql?([item]).should be_true
    [item].eql?([:yes]).should be_true
    [item].eql?([:no]).should be_false
  end
end
