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
end
