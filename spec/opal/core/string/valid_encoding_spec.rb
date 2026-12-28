# backtick_javascript: true

require 'spec_helper'

describe 'String#valid_encoding? with UTF-8' do
  it 'accepts primitive and boxed strings with multibyte characters' do
    'é中🚲'.valid_encoding?.should be_true
    'é中🚲'.dup.valid_encoding?.should be_true
  end

  it 'checks stored UTF-8 text independently of a subclass override of bytes' do
    subclass = Class.new(String) do
      def bytes
        [0xff]
      end
    end
    subclass.new('é🚲').valid_encoding?.should be_true
  end

  it 'encodes lone JavaScript surrogates as the replacement character' do
    str = `String.fromCharCode(0xd800)`
    str.bytes.should == [0xef, 0xbf, 0xbd]
    str.valid_encoding?.should be_true
  end

  it 'validates the original binary bytes when retagged as UTF-8' do
    valid = [0xc3, 0xa9].pack('C*').force_encoding('UTF-8')
    valid.valid_encoding?.should be_true
    valid.bytes.should == [0xc3, 0xa9]

    [[0xc3], [0xed, 0xa0, 0x80], [0xf4, 0x90, 0x80, 0x80]].each do |bytes|
      str = bytes.pack('C*')
      str.valid_encoding?.should be_true
      str.force_encoding('UTF-8').valid_encoding?.should be_false
      str.dup.valid_encoding?.should be_false
      str.bytes.should == bytes
    end
  end
end
