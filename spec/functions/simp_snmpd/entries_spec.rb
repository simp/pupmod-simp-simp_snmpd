require 'spec_helper'

describe 'simp_snmpd::entries' do
  context 'with only the Hash' do
    it { is_expected.to run.with_params({ 'a' => {}, 'b' => { 'ensure' => 'absent' } }).and_return('a' => 'present', 'b' => 'absent') }
  end

  context 'with the deprecated Array' do
    it { is_expected.to run.with_params({}, ['a', '--b']).and_return('a' => 'present', 'b' => 'absent') }
  end

  context 'with both, the Array entries are applied last' do
    it do
      is_expected.to run.with_params({ 'a' => { 'ensure' => 'absent' }, 'b' => {} }, ['a', '--b'])
                        .and_return('a' => 'present', 'b' => 'absent')
    end
  end

  context 'with an unknown option' do
    it { is_expected.to run.with_params({ 'a' => { 'ensrue' => 'absent' } }).and_raise_error(%r{unrecognized key 'ensrue'}) }
  end
end
