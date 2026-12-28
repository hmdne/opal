describe 'Array#[] with an integer index' do
  it 'checks both ends without wrapping large indices to 32 bits' do
    array = [false, 1]
    array[-2].should == false
    array[-3].should be_nil
    array[2].should be_nil
    array[2**32].should be_nil
    array[-(2**32)].should be_nil
  end
end
