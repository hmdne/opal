describe 'Array#[]= with an empty replacement' do
  it 'coerces an empty insertion and pads up to the start even for a zero count' do
    array = [1, 2]
    replacement = mock('replacement')
    replacement.should_receive(:to_ary).once.and_return([])
    array.send(:[]=, 1, 0, replacement).should equal(replacement)
    array.should == [1, 2]
    array[4, 0] = []
    array.should == [1, 2, nil, nil]
    array.freeze
    -> { array[1, 0] = [] }.should raise_error(FrozenError)
  end

  it 'truncates a suffix and returns the original replacement' do
    array = [1, 2, 3, 4]
    empty = []
    array.send(:[]=, -2, 3, empty).should equal(empty)
    array.should == [1, 2]
    array[0, 2] = []
    array.should == []
  end

  it 'preserves the tail of an interior deletion and pads beyond the end' do
    array = [1, 2, 3]
    array[1, 1] = []
    array.should == [1, 3]
    array[4, 1] = []
    array.should == [1, 3, nil, nil]
  end

  it 'deletes just the last element even when the count extends past it' do
    array = [1, 2, 3]
    empty = []
    array.send(:[]=, -1, 5, empty).should equal(empty)
    array.should == [1, 2]
    array[-1, 0] = empty
    array.should == [1, 2]
  end

  it 'coerces each non-integer argument and preserves the replacement' do
    start = mock('start')
    start.should_receive(:to_int).once.and_return(-2)
    count = mock('count')
    count.should_receive(:to_int).once.and_return(2)
    replacement = mock('replacement')
    replacement.should_receive(:to_ary).once.and_return([])
    array = [1, 2, 3]
    array.send(:[]=, start, count, replacement).should equal(replacement)
    array.should == [1]
  end

  it 'still checks negative counts, invalid starts and frozen receivers' do
    array = [1, 2]
    -> { array[-1, -1] = [] }.should raise_error(IndexError)
    -> { array[-3, 3] = [] }.should raise_error(IndexError)
    array.freeze
    -> { array[-1, 1] = [] }.should raise_error(FrozenError)
    array.should == [1, 2]
  end
end
