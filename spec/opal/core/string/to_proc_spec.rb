require 'spec_helper'

describe "Symbol#to_proc" do
  it "keeps a yielded array intact as the receiver" do
    [[1, 2], []].map(&:size).should == [2, 0]
    [[1, 2], []].map(&proc(&:size)).should == [2, 0]
    {a: 1}.map(&:first).should == [:a]
  end

  it "accepts additional arguments when curried" do
    :+.to_proc.curry(2)[2][3].should == 5
    :+.to_proc.curry[2, 3].should == 5
    -> { :+.to_proc.curry(0) }.should raise_error(ArgumentError)
  end

  it "keeps the anonymous receiver when asked for non-lambda parameters" do
    :+.to_proc.parameters(lambda: false).should == [[:req], [:rest]]
  end

  it "forwards extra arguments and consumes the block only once" do
    obj = Object.new
    def obj.collect_args(*args, &block)
      block ? block.call(*args) : args
    end

    pr = :collect_args.to_proc
    pr.call(obj, 1, 2) { |a, b| a + b }.should == 3
    pr.call(obj).should == []
    pr.call(obj, 3, 4).should == [3, 4]
  end

  it "distinguishes nil and false receivers from a missing receiver" do
    [nil, false].map(&:nil?).should == [true, false]
  end

  # bug #2417
  it "correctly passes method name to #method_missing" do
    obj = Object.new
    def obj.method_missing(*args); args; end;
    result = :a.to_proc.call(obj, 6, 7)
    result.should == [:a, 6, 7]
  end

  it "correctly passes a block to #method_missing" do
    obj = Object.new
    block = ->{}
    def obj.method_missing(*args, &block); block; end;
    result = :a.to_proc.call(obj, 1, 2, 3, &block)
    result.should == block
  end
end
