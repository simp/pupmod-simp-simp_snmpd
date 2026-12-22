require 'spec_helper'

describe 'simp_snmpd::usmuser_match' do
  let(:hex_line) { 'usmUser 1 3 0x80001f88 0x736e6d705f726f 0x736e6d705f726f NULL .1.3.6.1.6.3.10.1.1.3 0xabcd .1.3.6.1.6.3.10.1.2.4 0xef ""' }
  let(:quoted_line) { 'usmUser 1 3 0x80001f88 "snmp_ro" "snmp_ro" NULL .1.3.6.1.6.3.10.1.1.3 0xabcd' }
  let(:hex_other) { 'usmUser 1 3 0x80001f88 0x736e6d705f726f32 0x736e6d705f726f32 NULL .1.3.6.1.6.3.10.1.1.3 0xabcd' }
  let(:quoted_other) { 'usmUser 1 3 0x80001f88 "snmp_ro2" "snmp_ro2" NULL .1.3.6.1.6.3.10.1.1.3 0xabcd' }
  let(:create_line) { 'createUser snmp_ro SHA "authpassword" AES "privpassword"' }
  let(:dotted_line) { 'usmUser 1 3 0x8000 "axb" "axb" NULL .1' }

  def regex_for(name)
    Regexp.new(subject.execute(name))
  end

  it 'matches the hex-encoded name snmpd writes' do
    expect(hex_line).to match(regex_for('snmp_ro'))
  end

  it 'matches a quoted plain name' do
    expect(quoted_line).to match(regex_for('snmp_ro'))
  end

  it 'does not match another user whose name starts the same way' do
    expect(hex_other).not_to match(regex_for('snmp_ro'))
    expect(quoted_other).not_to match(regex_for('snmp_ro'))
  end

  it 'does not match a createUser line' do
    expect(create_line).not_to match(regex_for('snmp_ro'))
  end

  it 'escapes regular expression characters in the name' do
    expect(dotted_line).not_to match(regex_for('a.b'))
  end
end
