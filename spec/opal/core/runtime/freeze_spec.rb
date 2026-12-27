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
end
