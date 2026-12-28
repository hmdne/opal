# backtick_javascript: true

describe 'Array#push, #append and #<<' do
  it 'preserves single items and returns the receiver across different argument counts' do
    array = Class.new(Array).new
    item = [1, 2]
    array.push(item).should equal(array)
    array.first.should equal(item)
    array.push.should equal(array)
    array.push(false, nil).should equal(array)
    array.append(3).should equal(array)
    array.should == [item, false, nil, 3]
  end

  it 'preserves the native error when the array cannot grow any further' do
    array = []
    `array.length = 0xffffffff`
    -> { array.push(1); nil }.should raise_error(Exception) { |error|
      `error instanceof RangeError`.should == true
    }
    -> { array << 1; nil }.should raise_error(Exception) { |error|
      `error instanceof RangeError`.should == true
    }
  end

  it 'can append the receiver itself and rejects writes after freezing' do
    array = Class.new(Array).new
    (array << array).should equal(array)
    array.first.should equal(array)
    array.freeze
    -> { array << nil }.should raise_error(FrozenError)
  end
end
