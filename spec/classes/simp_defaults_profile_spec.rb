require 'spec_helper'

describe 'simp_snmpd' do
  on_supported_os.each do |os, os_facts|
    context "on #{os}" do
      let(:facts) { os_facts }
      let(:hiera_config) { File.expand_path('../fixtures/hieradata/hiera_compliance_engine.yaml', __dir__) }
      let(:fqdn) { os_facts[:networking][:fqdn] }

      context 'with simp:defaults enforced' do
        let(:facts) { os_facts.merge(custom_hiera: 'simp_defaults_enforced') }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_service('snmpd').with_ensure('running').with_enable(true) }
        it { is_expected.to contain_service('snmptrapd').with_ensure('stopped').with_enable(false) }
        it { is_expected.not_to contain_class('simp_snmpd::config::firewall') }

        {
          'snmpd.conf syslocation'                => 'syslocation Unknown',
          'snmpd.conf sysservices'                => 'sysservices 72',
          'snmpd.conf dontLogTCPWrappersConnects' => 'dontLogTCPWrappersConnects no',
          'snmpd.conf maxGetbulkRepeats'          => 'maxGetbulkRepeats 100',
          'snmpd.conf maxGetbulkResponses'        => 'maxGetbulkResponses 100',
          'snmpd.conf leave_pidfile'              => 'leave_pidfile no',
          'snmpd.conf agentaddress'               => 'agentaddress udp:127.0.0.1:161',
        }.each do |title, line|
          it { is_expected.to contain_file_line(title).with_line(line) }
        end
        it { is_expected.to contain_file_line('snmpd.conf sysname').with_line("sysname #{os_facts[:networking][:fqdn]}") }
        it { is_expected.to contain_file_line('snmpd.conf syscontact').with_line("syscontact root@#{os_facts[:networking][:fqdn]}") }
        it { is_expected.to contain_file_line('snmpd.conf default community 0').with_ensure('absent') }
        it { is_expected.to contain_file_line('sysconfig snmpd OPTIONS').with(path: '/etc/sysconfig/snmpd', line: 'OPTIONS="-LS0-6d"') }
        it { is_expected.to contain_file_line('snmpd.conf includeDir simp_snmpd_dir') }
        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d').with(purge: true, recurse: true) }
        ['view_systemview', 'view_iso1', 'group_readonly_group', 'group_readwrite_group', 'access_readaccess', 'access_systemwrite'].each do |f|
          it { is_expected.to contain_file("/etc/snmp/simp_snmpd.d/#{f}.conf").with_ensure('file') }
        end
        it { is_expected.to contain_file('/etc/snmp/snmpd.conf').with_mode('0600').without_ensure.without_content }
        it { is_expected.to contain_file('/etc/snmp/snmptrapd.conf').with_mode('0600').without_ensure.without_content }
        it { is_expected.to contain_file('/etc/snmp').with_mode('0750').without_ensure }
        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d/view_systemview.conf').with_mode('0600') }
        it { is_expected.to contain_file_line('simp_snmpd create user snmp_ro') }
        it { is_expected.to contain_file_line('simp_snmpd create user snmp_rw') }
      end

      context 'with simp:defaults enforced and an explicit override' do
        let(:facts) { os_facts.merge(custom_hiera: 'simp_defaults_with_override') }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_service('snmpd').with_ensure('stopped') }
        it { is_expected.to contain_file_line('snmpd.conf syslocation').with_line('syslocation Rack 7') }
        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d').without_purge }
      end

      context 'with simp_options::firewall set' do
        let(:facts) { os_facts.merge(custom_hiera: 'simp_defaults_firewall_on') }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_class('simp_snmpd::config::firewall') }
      end

      context 'with simp_options::firewall set and an empty agentaddress' do
        let(:facts) { os_facts.merge(custom_hiera: 'simp_defaults_firewall_empty_agentaddress') }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.not_to contain_file_line('snmpd.conf agentaddress') }
        it { is_expected.to contain_iptables__listen__udp('snmp-udp-161-ipv4') }
      end

      context 'with simp_options::firewall set and an agentaddress element that holds several addresses' do
        let(:facts) { os_facts.merge(custom_hiera: 'simp_defaults_firewall_comma_agentaddress') }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_file_line('snmpd.conf agentaddress').with_line('agentaddress udp:10.0.0.1:161,tcp:10.0.0.1:162') }
        it { is_expected.to contain_iptables__listen__udp('snmp-udp-161-ipv4') }
        it { is_expected.to contain_iptables__listen__tcp_stateful('snmp-tcp-162-ipv4') }
      end

      context 'with simp_options::firewall set and an explicit override' do
        let(:facts) { os_facts.merge(custom_hiera: 'simp_defaults_firewall_override') }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.not_to contain_class('simp_snmpd::config::firewall') }
      end
    end
  end
end
