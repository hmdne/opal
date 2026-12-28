describe 'Array methods taking an element count' do
  [:first, :last, :pop, :shift].each do |method|
    it "does not truncate large counts to 32 bits in ##{method}" do
      array = [false, nil, 1]
      array.send(method, 2**32).should == [false, nil, 1]
      array.should == ([:pop, :shift].include?(method) ? [] : [false, nil, 1])
    end
  end
end
