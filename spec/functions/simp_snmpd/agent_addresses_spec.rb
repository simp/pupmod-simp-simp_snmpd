require 'spec_helper'

describe 'simp_snmpd::agent_addresses' do
  it { is_expected.to run.with_params(nil).and_return([]) }
  it { is_expected.to run.with_params('absent').and_return([]) }
  it { is_expected.to run.with_params([]).and_return([]) }
  it { is_expected.to run.with_params(['udp:127.0.0.1:161', 'tcp:161']).and_return(['udp:127.0.0.1:161', 'tcp:161']) }
  it { is_expected.to run.with_params(['udp:127.0.0.1:161,tcp:161', 'udp6:[::1]:161']).and_return(['udp:127.0.0.1:161', 'tcp:161', 'udp6:[::1]:161']) }
end
