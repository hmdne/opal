# backtick_javascript: true

describe 'Module#attr_reader' do
  it 'reads a JavaScript getter only once per call' do
    object = Class.new { attr_reader :value }.new
    %x{
      let reads = 0;
      Object.defineProperty(#{object}, 'value', { get() { return ++reads; } });
    }
    object.value.should == 1
    object.value.should == 2
  end
end
