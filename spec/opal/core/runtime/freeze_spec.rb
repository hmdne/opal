# backtick_javascript: true

describe 'Frozen instance variables' do
  module OptionalFields
    def optional
      @optional &&= 42
    end

    def optional_defined
      defined?(@optional)
    end
  end

  class FreezeRecord
    include OptionalFields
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

    def fetch
      @value ||= yield
    end

    def replace
      @value &&= yield
    end
  end

  it 'reads absent variables in modules and blocks without defining them' do
    record = FreezeRecord.new
    record.optional.should == nil
    record.optional_defined.should == nil
    record.instance_variable_defined?(:@optional).should == false
    record.instance_eval { @missing }.should == nil
    record.instance_variable_defined?(:@missing).should == false
    record.freeze.optional.should == nil
    record.instance_eval { @missing }.should == nil
  end

  it 'distinguishes an explicit nil from an absent variable' do
    record = FreezeRecord.new
    record.instance_variable_set(:@optional, nil)
    record.optional_defined.should == 'instance-variable'
    record.remove_instance_variable(:@optional)
    record.optional_defined.should == nil
  end

  it 'short-circuits logical assignments without writing to a frozen receiver' do
    record = FreezeRecord.new
    record.update { 0 }
    record.freeze.fetch.should == 0

    record = FreezeRecord.new
    record.update { false }
    record.freeze.replace.should == false
  end

  it 'evaluates the right side before rejecting a logical assignment that must write' do
    calls = 0
    record = FreezeRecord.new.freeze
    -> { record.replace { calls += 1 } }.should raise_error(FrozenError)
    record = FreezeRecord.new
    record.update { nil }
    -> { record.freeze.fetch { calls += 1 } }.should raise_error(FrozenError)
    calls.should == 2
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

  it 'keeps comparison and lazy singleton state out of the receiver properties' do
    [FreezeRecord.new, []].each do |record|
      record <=> record
      record.freeze
      record.singleton_class.frozen?.should == true
      `#{record}.hasOwnProperty('$$meta')`.should == false
      `#{record}.hasOwnProperty('$$comparable')`.should == false
    end
  end

  it 'finds and clones a singleton class first requested after freezing' do
    record = FreezeRecord.new.freeze
    singleton = record.singleton_class
    record.is_a?(singleton).should == true
    `Opal.get_ancestors(#{record})`.first.should equal(singleton)

    copy = record.clone(freeze: false)
    `#{copy}.$$meta != null`.should == true
    copy.singleton_class.should_not equal(singleton)
    copy.singleton_class.frozen?.should == false
    copy.is_a?(singleton).should == false
  end

  it 'retains singleton methods when cloning a frozen receiver' do
    record = FreezeRecord.new
    def record.value
      super + 1
    end
    record.freeze
    record.value.should == 2
    copy = record.clone
    copy.value.should == 2
    copy.clone.value.should == 2
    record.dup.value.should == 1
  end

  it 'can create singleton classes for frozen modules and classes' do
    [Module.new, Class.new].each do |mod|
      klass = mod.class
      mod.freeze
      singleton = mod.singleton_class
      singleton.frozen?.should == true
      mod.singleton_class.should equal(singleton)
      mod.class.should equal(klass)
    end
  end

  it 'compares immediate values without adding properties' do
    [true, false, nil].each do |value|
      (value <=> value).should == 0
      (value <=> Object.new).should == nil
      value.singleton_class.should equal(value.class)
    end
  end

  it 'clears the recursion guard after comparing frozen receivers' do
    klass = Class.new do
      include Comparable

      def <=>(other)
        super
      end
    end
    first = klass.new.freeze
    second = klass.new.freeze
    2.times { (first == second).should == false }
    `#{first}.$$comparable`.should == false
    `#{second}.$$comparable == null`.should == true
  end

  it 'leaves hidden, symbol and internal JavaScript fields writable' do
    [['cache', false], [`Symbol('cache')`, true], [`Symbol('hidden')`, false], ['$$cache', true]].each do |field, enumerable|
      record = FreezeRecord.new
      `Object.defineProperty(#{record}, #{field}, { writable: true, enumerable: #{enumerable} })`
      record.freeze
      `Reflect.set(#{record}, #{field}, 2)`.should == true
      `Reflect.set(#{record}, "value", 2)`.should == false
    end
  end
end
