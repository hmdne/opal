# backtick_javascript: true

require 'strscan'

describe "StringScanner#scan" do
  it "accepts a frozen regexp" do
    scanner = StringScanner.new("A")
    scanner.scan(/a/i.freeze).should == "A"
  end

  it "keeps flags and starts at the current position when reusing a global regexp" do
    scanner = StringScanner.new("Aa")
    pattern = `/a/gi`
    scanner.scan(pattern).should == "A"
    scanner.scan(pattern).should == "a"
  end

  context "when the regex has multiple alternatives" do
    it "still anchors to the beginning of the remaining text" do
      # regression test; see GH issue 1074
      scanner = StringScanner.new("10\nb = `2E-16`")
      scanner.scan(/[\d_]+\.[\d_]+\b|[\d_]+(\.[\d_]+)?[eE][-+]?[\d_]+\b/).should be_nil
    end
  end
end
