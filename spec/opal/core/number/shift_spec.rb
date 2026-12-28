require 'spec_helper'

describe 'Number bit shifts' do
  it 'truncates fractional counts toward zero before choosing the direction' do
    (7 << -1.5).should == 3
    (7 >> -1.5).should == 14
    (7 << 0.9).should == 7
    (7 >> 1.5).should == 3
  end

  it 'calls to_int once per shift for a non-numeric count' do
    count = mock('count')
    count.should_receive(:to_int).twice.and_return(-2)
    (8 << count).should == 2
    (8 >> count).should == 32
  end

  it 'preserves bits outside the signed 32-bit range' do
    (1 << 31).should == 2**31
    (3 >> -32).should == 3 * 2**32
    (-3 << 32).should == -3 * 2**32
    (2**32 >> 1).should == 2**31
    ((2**40 + 1) << 0).should == 2**40 + 1
    ((-2**40 - 1) >> 32).should == -257
  end

  it 'extends the sign even when the power of two would overflow' do
    (-7 >> 1024).should == -1
    (7 << -1024).should == 0
    (0 << 1024).should == 0
  end

  it 'retains both high and low bits when masking a shifted integer' do
    mask = (1 << 40) + (1 << 31) + 3
    (mask & -2).should == mask - 1
    ((-1 << 32) & mask).should == 2**40
    ((-1 << 40) & (-1 << 32)).should == -2**40
  end

  it 'checks shifted rounding precisions against the signed int range' do
    42.round((1 << 31) - 1).should == 42
    42.round(-1 << 31).should == 0
    -> { 42.round((-1 << 31) - 1) }.should raise_error(RangeError)
  end
end
