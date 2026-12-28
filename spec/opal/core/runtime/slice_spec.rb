# backtick_javascript: true

describe 'Opal.slice' do
  it 'copies argument lists with negative and clipped bounds into fresh arrays' do
    args = `(function() { return arguments; })(0, false, nil, 3, 4, 5)`
    `Opal.slice(args, 2, 1)`.should == []
    `Opal.slice(args, -1)`.should == [5]
    `Opal.slice(args, -5, -3)`.should == [false, nil]
    `Opal.slice(args, 3, 10)`.should == [3, 4, 5]
    `Opal.slice(args, 1, -1)`.should == [false, nil, 3, 4]
    `Opal.slice(args, -10, -1)`.should == [0, false, nil, 3, 4]
  end

  it 'reads each selected element once in order and leaves the source untouched' do
    reads = []
    source = `{
      length: 4,
      get 1() { reads.push(1); return 'a'; },
      get 2() { reads.push(2); return 'b'; }
    }`
    copy = `Opal.slice(source, 1, 3)`
    copy.should == %w[a b]
    reads.should == [1, 2]
    copy.clear
    `Opal.slice(source, 1, 3)`.should == %w[a b]
  end
end
