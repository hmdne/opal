describe 'super without explicit argument' do
  it 'forwards updated arguments and the block only for the current call' do
    parent = Class.new do
      def price(rate, units)
        amount = rate * units
        block_given? ? yield(amount) : amount
      end
    end
    child = Class.new(parent) do
      def price(rate, units = 2)
        rate -= 1
        super
      end
    end

    item = child.new
    item.price(4) { |amount| amount + 1 }.should == 7
    item.price(3, 5).should == 10
  end

  it 'passes arguments named with js reserved word' do
    parent = Class.new do
      def test_args(*args) = args
      def test_rest_args(*args) = args
      def test_kwargs(**args) = args
      def test_rest_kwargs(**args) = args
    end
    klass = Class.new(parent) do
      def test_args(native) = super
      def test_rest_args(*native) = super
      def test_kwargs(native:) = super
      def test_rest_kwargs(**native) = super
    end

    klass.new.test_args(1).should == [1]
    klass.new.test_rest_args(2).should == [2]
    klass.new.test_kwargs(native: 3).should == {native: 3}
    klass.new.test_rest_kwargs(native: 4).should == {native: 4}
  end
end

describe 'cached super lookup' do
  it 'observes new, replaced and removed methods on an intermediate class' do
    base = Class.new do
      def value = :base
    end
    parent = Class.new(base)
    child = Class.new(parent) do
      def value = super
    end

    item = child.new
    item.value.should == :base
    parent.define_method(:value) { :added }
    item.value.should == :added
    parent.define_method(:value) { :replaced }
    item.value.should == :replaced
    parent.remove_method(:value)
    item.value.should == :base
  end

  it 'stops dispatching to an undefined method' do
    parent = Class.new do
      def value = :parent
    end
    child = Class.new(parent) do
      def value = super()
    end

    item = child.new
    item.value.should == :parent
    parent.undef_method(:value)
    -> { item.value }.should raise_error(NoMethodError)
  end
end

class ABlockWithSuperSpec
  BLOCK = proc {
    return [self, super()]
  }
  def foo; :foo; end
  def bar; :bar; end
  def foo_bar; [foo, bar]; end
end

describe "a block with super" do
  it "can be used to define multiple methods" do
    block = nil

    c = Class.new(ABlockWithSuperSpec) {
      define_method :foo, ABlockWithSuperSpec::BLOCK
      define_method :bar, ABlockWithSuperSpec::BLOCK
      define_method :foo_bar, ABlockWithSuperSpec::BLOCK
    }

    obj = c.new
    obj.foo.should == [obj, :foo]
    obj.bar.should == [obj, :bar]
    obj.foo_bar.should == [obj, [[obj, :foo], [obj, :bar]]]
  end
end
