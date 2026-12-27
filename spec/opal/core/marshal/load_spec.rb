describe "Marshal.load" do
  it 'loads array with instance variable' do
    a = Marshal.load("\x04\bI[\bi\x06i\ai\b\x06:\n@ivari\x01{")
    a.should == [1, 2, 3]
    a.instance_variable_get(:@ivar).should == 123
  end

  it 'loads a hash with a default value (hash_def)' do
    hash = Marshal.load("\x04\b}\x06i\x06i\a:\bdef")
    hash.should == { 1 => 2 }
    hash.default.should == :def
  end

  it 'preserves links to the enclosing struct and shared members' do
    klass = Struct.new('MarshalLinks', :left, :right)
    shared = []
    object = klass.new(shared, shared)
    shared << object

    loaded = Marshal.load(Marshal.dump(object))
    loaded.left.first.should equal(loaded)
    loaded.right.should equal(loaded.left)
  ensure
    Struct.send(:remove_const, :MarshalLinks)
  end
end
