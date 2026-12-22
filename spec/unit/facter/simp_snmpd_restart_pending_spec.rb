require 'spec_helper'

describe 'simp_snmpd_restart_pending' do
  let(:marker) { '/var/lib/net-snmp/simp_snmpd.restart' }

  before :each do
    Facter.clear
    allow(Facter.fact(:kernel)).to receive(:value).and_return('Linux')
  end

  after :each do
    Facter.clear
  end

  it 'is true while the marker file exists' do
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with(marker).and_return(true)
    expect(Facter.fact(:simp_snmpd_restart_pending).value).to be(true)
  end

  it 'is false when there is no marker file' do
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with(marker).and_return(false)
    expect(Facter.fact(:simp_snmpd_restart_pending).value).to be(false)
  end

  it 'only reads the marker, and never writes it' do
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with(marker).and_return(true)
    expect(File).not_to receive(:write)
    expect(File).not_to receive(:delete)
    Facter.fact(:simp_snmpd_restart_pending).value
  end
end
