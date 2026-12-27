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
