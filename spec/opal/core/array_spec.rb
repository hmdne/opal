describe 'Array#hash' do
  it 'hashes a shared child on every visit' do
    item = mock('item')
    item.should_receive(:hash).twice.and_return(42)
    child = [item]
    [child, child].hash
  end

  it 'forgets a child that raised even when the parent is still being hashed' do
    item = Object.new
    def item.hash
      raise 'first visit' unless @visited
      42
    ensure
      @visited = true
    end
    child = [item]
    parent = Object.new
    parent.define_singleton_method(:hash) do
      begin
        child.hash
      rescue RuntimeError
        child.hash
      end
    end
    [parent].hash.should == [child].hash
  end
end
