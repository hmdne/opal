require 'spec_helper'

describe 'String#unpack' do
  it 'counts U* offsets in UTF-8 bytes and returns one value per codepoint' do
    text = "aé中🚲z".dup
    text.unpack('U*').should == [97, 233, 0x4e2d, 0x1f6b2, 122]
    text.unpack('U*', offset: 3).should == [0x4e2d, 0x1f6b2, 122]
    text.unpack('U*', offset: 6).should == [0x1f6b2, 122]
    text.unpack('U*', offset: 10).should == [122]
    text.unpack('U*', offset: 11).should == []
  end

  it 'rejects U* offsets inside a multibyte character or past the end' do
    [1, 3, 4, 6, 7, 8].each do |offset|
      -> { 'é中🚲'.unpack('U*', offset: offset) }.should raise_error(ArgumentError, 'malformed UTF-8 character')
    end
    -> { 'é中🚲'.unpack('U*', offset: 10) }.should raise_error(ArgumentError, 'offset outside of string')
  end

  it 'coerces offsets to integers before locating a UTF-8 boundary' do
    offset = mock('offset')
    offset.should_receive(:to_int).once.and_return(2)
    'éx'.unpack('U*', offset: offset).should == [120]
    'éx'.unpack('U*', offset: 2.5).should == [120]
    -> { 'éx'.unpack('U*', offset: '2') }.should raise_error(TypeError)
  end

  it 'also returns whole codepoints when U* uses the byte decoder' do
    [0xf0, 0x9f, 0x9a, 0xb2].pack('C*').unpack('U*').should == [0x1f6b2]
    'a🚲'.unpack('CU*').should == [97, 0x1f6b2]
    '🚲'.unpack1('U*').should == 0x1f6b2
  end

  it 'correctly unpacks with U* strings with latin-1 characters' do
    'café'.unpack('U*').should == [99, 97, 102, 233]
    [99, 97, 102, 233].pack('U*').unpack('U*').should == [99, 97, 102, 233]
  end

  it 'correctly unpacks with U* strings with latin-2 characters' do
    'pół'.unpack('U*').should == [112, 243, 322]
    [112, 243, 322].pack('U*').unpack('U*').should == [112, 243, 322]
  end

  it 'correctly unpacks with c* strings with latin-2 characters' do
    'ść'.unpack('c*').should == [-59, -101, -60, -121]
  end

  it 'correctly unpacks with s* binary strings' do
    "\xc8\x01".unpack('s*').should == [456]
    [678].pack('s').unpack('s').should == [678]
  end
end
