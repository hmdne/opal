describe "If statement" do
  it "keeps flip-flop state separate from a safe navigation receiver" do
    def select_interval(items)
      items&.select { |i| true if (i == 2)..(i == 3) }
    end

    select_interval([1, 2, 3, 4]).should == [2, 3]
  end

  it "returns when wrapped" do
    begin
      123

      if true
        foo while false

        5
      end
    end.should == 5
  end
end
