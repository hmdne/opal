# backtick_javascript: true

describe 'Frozen instance variables' do
  class FreezeRecord
    attr_reader :value

    def initialize
      @value = 1
    end

    def update
      @value = yield
    end

    def add_field
      @other = yield
    end
  end

  it 'raises after evaluating the RHS even when it freezes the receiver' do
    record = FreezeRecord.new
    -> { record.update { record.freeze; 2 } }.should raise_error(FrozenError) { |error|
      error.receiver.should equal(record)
    }
    record.value.should == 1
  end

  it 'evaluates the RHS once before rejecting a new variable' do
    record = FreezeRecord.new.freeze
    calls = 0
    -> { record.add_field { calls += 1 } }.should raise_error(FrozenError)
    calls.should == 1
    record.instance_variable_defined?(:@other).should == false
  end

  it 'keeps values read-only while allowing a mutable duplicate' do
    record = FreezeRecord.new.freeze
    `Reflect.set(#{record}, "value", 2)`.should == false
    record.value.should == 1
    copy = record.dup
    copy.update { false }.should == false
    copy.value.should == false
  end

  it 'keeps lazy singleton classes and comparison state local to each frozen object' do
    first = FreezeRecord.new.freeze
    second = FreezeRecord.new.freeze
    `Object.isFrozen(#{first})`.should == true
    singleton = first.singleton_class
    singleton.frozen?.should == true
    second.singleton_class.should_not equal(singleton)
    first.singleton_class.should equal(singleton)
    (first <=> second).should == nil
    (first <=> first).should == 0
    `#{first}.$$comparable`.should == true
    `#{second}.$$comparable == null`.should == true
  end

  it 'preserves a singleton class created before freezing' do
    record = FreezeRecord.new
    singleton = record.singleton_class
    record.freeze
    record.singleton_class.should equal(singleton)
    singleton.frozen?.should == true
    `Reflect.set(#{record}, "value", 2)`.should == false
  end

  it 'leaves hidden, symbol and internal JavaScript fields writable' do
    [['cache', false], [`Symbol('cache')`, true], ['$$cache', true]].each do |field, enumerable|
      record = FreezeRecord.new
      `Object.defineProperty(#{record}, #{field}, { writable: true, enumerable: #{enumerable} })`
      record.freeze
      `Reflect.set(#{record}, #{field}, 2)`.should == true
      `Reflect.set(#{record}, "value", 2)`.should == false
    end
  end
end
