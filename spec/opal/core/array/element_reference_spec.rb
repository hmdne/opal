describe 'Array#[] with an integer index' do
  it 'checks both ends without wrapping large indices to 32 bits' do
    array = [false, 1]
    array[-2].should == false
    array[-3].should be_nil
    array[2].should be_nil
    array[2**32].should be_nil
    array[-(2**32)].should be_nil
  end

  it 'coerces both arguments in order before checking slice bounds' do
    calls = []
    start = Object.new
    count = Object.new
    start.define_singleton_method(:to_int) { calls << :start; -4 }
    count.define_singleton_method(:to_int) { calls << :count; 1 }
    [1, 2][start, count].should be_nil
    calls.should == [:start, :count]
  end

  it 'distinguishes an empty slice at the end from one past the end' do
    array = [1, 2]
    array[-2, 2**32].should == array
    array[2, 1].should == []
    array[3, 0].should be_nil
  end
end
