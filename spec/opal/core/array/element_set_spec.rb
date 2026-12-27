describe 'Array#[]= with an empty replacement' do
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
end
