describe 'Guarded sends' do
  it 'evaluates the receiver and arguments once in order, even on fallback' do
    log = []
    obj = Object.new
    def obj.send(name, value)
      [name, value]
    end

    record = ->(value) { log << value; value }
    record.call(obj).send(record.call(:missing), record.call(7)).should == [:missing, 7]
    log.should == [obj, :missing, 7]
    nil&.send(record.call(:missing)).should == nil
    log.should == [obj, :missing, 7]
  end

  it 'checks for overrides at each invocation and resolves the target after argument evaluation' do
    obj = Object.new
    def obj.price(value)
      value
    end

    read = -> { obj.send(:price, 5) }
    read.call.should == 5
    change = -> { obj.define_singleton_method(:price) { |value| value * 2 }; 6 }
    obj.send(:price, change.call).should == 12
    obj.define_singleton_method(:send) { |name, value| [name, value] }
    read.call.should == [:price, 5]
    obj.__send__(:price, 5).should == 10
  end

  it 'preserves method_missing, non-identifier names and invalid argument errors' do
    obj = Object.new
    def obj.method_missing(name, *args)
      [name, args]
    end

    obj.__send__('not a method', 1, 2).should == [:'not a method', [1, 2]]
    [3].send(:[], 0).should == 3
    -> { obj.send(1) }.should raise_error(TypeError)
  end
end
