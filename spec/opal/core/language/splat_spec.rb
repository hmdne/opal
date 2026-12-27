describe 'A leading array splat' do
  it 'returns a mutable copy when to_a returns a frozen array' do
    source = [1, 2].freeze
    value = Object.new
    value.define_singleton_method(:to_a) { source }

    copy = [*value]
    copy << 3
    copy.should == [1, 2, 3]
    source.should == [1, 2]
  end

  it 'copies the result of to_a before evaluating later elements' do
    source = [1, 2]
    value = Object.new
    value.define_singleton_method(:to_a) { source }

    [*value, *source.clear].should == [1, 2]
  end
end
