# frozen_string_literal: true

describe 'A packed integer array literal' do
  it 'restores signed deltas across nils, long runs and the full supported range' do
    table = [
      -1_000_000, 1_000_000, -1_000_000, nil, nil, nil, 0, -14, 14,
      42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42,
      42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42,
      42, nil, 42, nil
    ]

    prefix = [-1_000_000, 1_000_000, -1_000_000, nil, nil, nil, 0, -14, 14]
    table.should == prefix + [42] * 33 + [nil, 42, nil]
  end
end
