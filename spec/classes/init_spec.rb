require 'spec_helper'

describe 'simp_snmpd' do
  on_supported_os.each do |os, os_facts|
    context "on #{os}" do
      let(:facts) { os_facts }

      context 'bare include' do
        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_class('simp_snmpd::install').that_comes_before('Class[simp_snmpd::config]') }
        it { is_expected.to contain_package('net-snmp').with_ensure('installed') }
        it { is_expected.to contain_class('simp_snmpd::service') }
        it { is_expected.not_to contain_service('snmpd') }
        it { is_expected.not_to contain_service('snmptrapd') }
        it { is_expected.not_to contain_class('snmp') }
        it { is_expected.not_to contain_class('simp_snmpd::rsync') }
        it { is_expected.not_to contain_class('simp_snmpd::config::users') }
        it { is_expected.not_to contain_class('simp_snmpd::config::firewall') }
        it { is_expected.not_to contain_class('simp_snmpd::config::logging') }
        it { is_expected.to have_file_line_resource_count(0) }
        it { is_expected.to have_file_resource_count(0) }
        it { is_expected.to have_simp_snmpd__config__entry_resource_count(0) }
      end

      context 'with the service managed' do
        let(:params) { { snmpd_service_ensure: 'running', snmpd_service_startatboot: true } }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_service('snmpd').with_ensure('running').with_enable(true) }
        it { is_expected.not_to contain_service('snmptrapd') }
      end

      context 'with one setting' do
        let(:params) { { location: 'Rack 7' } }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to have_file_line_resource_count(1) }
        it do
          is_expected.to contain_file_line('snmpd.conf syslocation').with(
            path: '/etc/snmp/snmpd.conf',
            line: 'syslocation Rack 7',
            multiple: true,
            require: 'Package[net-snmp]',
          )
        end
        it { is_expected.not_to contain_file('/etc/snmp/simp_snmpd.d') }
      end

      context 'with the file modes set' do
        let(:params) { { service_config_perms: '0640', service_config_dir_perms: '0755', trap_service_ensure: 'running' } }

        it { is_expected.to contain_file('/etc/snmp/snmpd.conf').with(mode: '0640', require: 'Package[net-snmp]').without_ensure.without_content }
        it { is_expected.to contain_file('/etc/snmp/snmptrapd.conf').with(mode: '0640', require: 'Package[net-snmp]').without_ensure }
        it { is_expected.to contain_file('/etc/snmp').with(mode: '0755', require: 'Package[net-snmp]').without_ensure }
      end

      context 'with only the file mode set' do
        let(:params) { { service_config_perms: '0640' } }

        it { is_expected.to contain_file('/etc/snmp/snmpd.conf').with_mode('0640') }
        it { is_expected.not_to contain_file('/etc/snmp/snmptrapd.conf') }
        it { is_expected.not_to contain_file('/etc/snmp') }
      end

      context 'with the file modes set and a view' do
        let(:params) { { service_config_perms: '0640', service_config_dir_perms: '0755', view_hash: { 'v' => { 'included' => ['.1'] } } } }

        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d').with_mode('0755') }
        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d/view_v.conf').with_mode('0640') }
      end

      context 'with a view and no file modes set' do
        let(:params) { { view_hash: { 'v' => { 'included' => ['.1'] } } } }

        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d').with_mode('0750') }
        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d/view_v.conf').with_mode('0600') }
        it { is_expected.not_to contain_file('/etc/snmp/snmpd.conf') }
        it { is_expected.not_to contain_file('/etc/snmp') }
      end

      context 'with a setting an earlier release wrote to agent.conf' do
        let(:params) { { maxgetbulkrepeats: 50 } }

        it { is_expected.to contain_file_line('snmpd.conf maxGetbulkRepeats').with_line('maxGetbulkRepeats 50') }
        it do
          is_expected.to contain_exec('agent.conf old maxGetbulkRepeats').with(
            command: "sed -i -E '/^[[:space:]]*maxGetbulkRepeats[[:space:]]/d' /etc/snmp/simp_snmpd.d/agent.conf",
            onlyif: "grep -qE '^[[:space:]]*maxGetbulkRepeats[[:space:]]' /etc/snmp/simp_snmpd.d/agent.conf",
            require: 'Package[net-snmp]',
          )
        end
        it { is_expected.not_to contain_file_line('agent.conf old maxGetbulkRepeats') }
        it { is_expected.not_to contain_file('/etc/snmp/simp_snmpd.d/agent.conf') }
        it { is_expected.to have_file_line_resource_count(1) }
      end

      context 'with a setting an earlier release did not write to agent.conf' do
        let(:params) { { location: 'Rack 7' } }

        it { is_expected.not_to contain_exec('agent.conf old maxGetbulkRepeats') }
        it { is_expected.not_to contain_file('/etc/snmp/simp_snmpd.d/agent.conf') }
      end

      context 'with a setting that has no line yet' do
        let(:params) { { location: 'Rack 7' } }

        it 'is added under the packaged header, above the includeDir lines' do
          is_expected.to contain_file_line('snmpd.conf syslocation').with(
            after: '^# System contact information\\s*$',
            replace_all_matches_not_matching_line: true,
          )
        end
      end

      context 'with a setting set to absent' do
        let(:params) { { sysname: 'absent' } }

        it do
          is_expected.to contain_file_line('snmpd.conf sysname').with(
            ensure: 'absent', match_for_absence: true, multiple: true,
          )
        end
      end

      context 'with agentaddress' do
        let(:params) { { agentaddress: ['udp:127.0.0.1:161', 'tcp:161'] } }

        it { is_expected.to contain_file_line('snmpd.conf agentaddress').with_line('agentaddress udp:127.0.0.1:161,tcp:161') }
        it { is_expected.to contain_file_line('snmpd.conf agentaddress').with_after('^# System contact information\\s*$') }
        it { is_expected.to contain_file_line('snmpd.conf agentaddress').without_replace_all_matches_not_matching_line }
        it { is_expected.to contain_file_line('snmpd.conf agentaddress stale').with_ensure('absent') }
      end

      context 'with default_community absent' do
        let(:params) { { default_community: 'absent' } }

        it { is_expected.to have_file_line_resource_count(4) }
        it { is_expected.to contain_file_line('snmpd.conf default community 0').with_ensure('absent') }
        it { is_expected.to contain_file_line('snmpd.conf default community 0').with_match('^\\s*rocommunity6?\\s+public(\\s|$)') }
      end

      context 'with a view' do
        let(:params) { { view_hash: { 'systemview' => { 'included' => ['.1.3.6.1.2.1.1'] } } } }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d').with_ensure('directory').without_purge }
        it do
          is_expected.to contain_file('/etc/snmp/simp_snmpd.d/view_systemview.conf').with(
            ensure: 'file', content: "# Managed by Puppet (simp_snmpd)\nview systemview included .1.3.6.1.2.1.1\n",
          )
        end
        it { is_expected.to contain_file_line('snmpd.conf includeDir simp_snmpd_dir').with_line('includeDir /etc/snmp/simp_snmpd.d') }
        it { is_expected.to contain_file_line('snmpd.conf includeDir simp_snmpd_dir').without_after }
      end

      # Earlier releases wrote these lines into snmpd.conf; a line left there
      # keeps granting access whatever the drop-in files say.
      context 'with a view, a group and an access entry' do
        let(:params) do
          {
            view_hash: { 'systemview' => { 'included' => ['.1.3.6.1.2.1.1'] }, 'iso1' => { 'ensure' => 'absent' } },
            group_hash: { 'readonly_group' => { 'secname' => ['snmp_ro'] } },
            access_hash: { 'readaccess' => { 'groups' => ['readonly_group', 'other_group'], 'view' => { 'read' => 'systemview' } },
                           'gone' => { 'ensure' => 'absent', 'groups' => 'old_group' } },
          }
        end

        it { is_expected.to compile.with_all_deps }
        it do
          is_expected.to contain_file_line('snmpd.conf old view systemview').with(
            ensure: 'absent', match_for_absence: true, multiple: true, match: '^\\s*(?i:view)\\s+systemview\\s',
          ).that_requires('Package[net-snmp]')
        end
        it { is_expected.to contain_file_line('snmpd.conf old view iso1').with_ensure('absent') }
        it { is_expected.to contain_file_line('snmpd.conf old group readonly_group').with_match('^\\s*(?i:group)\\s+readonly_group\\s') }
        # An access line starts with the group, not with the entry's name.
        it { is_expected.to contain_file_line('snmpd.conf old access readonly_group').with_ensure('absent') }
        it { is_expected.to contain_file_line('snmpd.conf old access other_group').with_ensure('absent') }
        it { is_expected.to contain_file_line('snmpd.conf old access old_group').with_ensure('absent') }
        it { is_expected.not_to contain_file_line('snmpd.conf old access readaccess') }
        it { is_expected.not_to contain_file_line('snmpd.conf old access gone') }
      end

      context 'with the same group in two access entries' do
        let(:params) do
          { access_hash: { 'a' => { 'groups' => ['g'], 'view' => { 'read' => 'v' } }, 'b' => { 'groups' => ['g'], 'view' => { 'read' => 'v' } } } }
        end

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to have_file_line_resource_count(2) }
      end

      context 'with a view set to absent' do
        let(:params) { { view_hash: { 'iso1' => { 'ensure' => 'absent' } } } }

        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d/view_iso1.conf').with_ensure('absent') }
        it { is_expected.not_to contain_file('/etc/snmp/simp_snmpd.d') }
      end

      context 'with dlmods_entries and the deprecated dlmods' do
        let(:params) { { dlmods_entries: { 'a' => {}, 'b' => { 'ensure' => 'absent' } }, dlmods: ['c', '--a'] } }

        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d/dlmod_a.conf').with_ensure('absent') }
        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d/dlmod_b.conf').with_ensure('absent') }
        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d/dlmod_c.conf').with_content(%r{dlmod c /usr/lib64/snmp/dlmod/c\.so}) }
        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d/dlmod.conf').with_ensure('absent') }
      end

      context 'with purge_simp_snmpd_dir' do
        let(:params) { { purge_simp_snmpd_dir: true } }

        it { is_expected.to contain_file('/etc/snmp/simp_snmpd.d').with(purge: true, recurse: true) }
      end

      context 'with v3_users_hash' do
        let(:params) { { v3_users_hash: { 'snmp_ro' => { 'authpass' => 'authpassword', 'privpass' => 'privpassword' } } } }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_exec('simp_snmpd stop snmpd') }
        it do
          is_expected.to contain_file_line('simp_snmpd create user snmp_ro').with_line(
            sensitive('createUser snmp_ro SHA "authpassword" AES "privpassword"'),
          )
        end
        it { is_expected.not_to contain_file_line('simp_snmpd remove user snmp_ro') }

        # A run that fails between the stop and the start leaves the marker, and
        # the next run starts snmpd even though it isn't running.
        it { is_expected.to contain_exec('simp_snmpd stop snmpd').with_command(%r{touch /var/lib/net-snmp/simp_snmpd.restart && systemctl stop snmpd}) }
        it do
          is_expected.to contain_exec('simp_snmpd start snmpd').with(
            onlyif: 'test -e /var/lib/net-snmp/simp_snmpd.restart',
            refreshonly: nil,
          ).with_command(%r{systemctl is-active --quiet snmpd \|\| systemctl start snmpd.*rm -f /var/lib/net-snmp/simp_snmpd.restart})
        end
        it { is_expected.to contain_exec('simp_snmpd start snmpd').that_requires('Exec[simp_snmpd stop snmpd]') }
      end

      context 'with a user change and snmpd kept stopped' do
        let(:params) do
          { snmpd_service_ensure: 'stopped', v3_users_hash: { 'snmp_ro' => { 'authpass' => 'authpassword', 'privpass' => 'privpassword' } } }
        end

        it { is_expected.to contain_exec('simp_snmpd start snmpd').with_command('rm -f /var/lib/net-snmp/simp_snmpd.restart') }
      end

      context 'with a user to remove that snmpd does not have' do
        let(:params) { { v3_users_hash: { 'old_user' => { 'ensure' => 'absent' } } } }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_file('/var/lib/net-snmp/snmpd.conf') }
        # A `createUser` line left from before would bring the user back.
        it do
          is_expected.to contain_file_line('simp_snmpd remove createUser old_user').with(
            ensure: 'absent', match_for_absence: true, match: '^\\s*createUser\\s+old_user\\s',
          )
        end
        it { is_expected.not_to contain_file_line('simp_snmpd remove user old_user') }
        # Nothing to stop, but a marker left by a failed run is still acted on.
        it { is_expected.not_to contain_exec('simp_snmpd stop snmpd') }
        it { is_expected.to contain_exec('simp_snmpd start snmpd').with_onlyif('test -e /var/lib/net-snmp/simp_snmpd.restart') }
      end

      context 'with a user to remove that snmpd has' do
        let(:params) { { v3_users_hash: { 'old_user' => { 'ensure' => 'absent' } } } }
        let(:facts) do
          os_facts.merge(snmpv3_user: { 'old_user' => { 'engine' => '0x80001f88', 'authproto' => 'x', 'privproto' => 'y', 'authhash' => 'a', 'privhash' => 'b' } })
        end

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_file_line('simp_snmpd remove user old_user').with_ensure('absent') }
        it { is_expected.to contain_file_line('simp_snmpd remove createUser old_user').that_requires('Exec[simp_snmpd stop snmpd]') }
        it { is_expected.to contain_file_line('simp_snmpd remove createUser old_user').that_comes_before('Exec[simp_snmpd start snmpd]') }
      end

      context 'with v3_users_hash and the service managed' do
        let(:params) do
          {
            snmpd_service_ensure: 'running',
            v3_users_hash: { 'snmp_ro' => { 'authpass' => 'authpassword', 'privpass' => 'privpassword' } },
          }
        end

        # snmpd reads `createUser` lines only when it starts.
        it { is_expected.to contain_class('simp_snmpd::config::users').that_comes_before('Class[simp_snmpd::service]') }
        it { is_expected.to contain_file_line('simp_snmpd create user snmp_ro').that_comes_before('Service[snmpd]') }
        it { is_expected.to contain_exec('simp_snmpd start snmpd').that_comes_before('Service[snmpd]') }
      end

      context 'with ensure absent' do
        let(:params) { { ensure: 'absent', location: 'x' } }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_package('net-snmp').with_ensure('absent') }
        it { is_expected.not_to contain_class('simp_snmpd::config') }
      end

      context 'with ensure absent and the services set to run' do
        let(:params) do
          { ensure: 'absent', snmpd_service_ensure: 'running', snmpd_service_startatboot: true,
            trap_service_ensure: 'running' }
        end

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_service('snmpd').with(ensure: 'stopped', enable: false).that_comes_before('Package[net-snmp]') }
        it { is_expected.to contain_service('snmptrapd').with(ensure: 'stopped').that_comes_before('Package[net-snmp]') }
        it { is_expected.to contain_package('net-snmp').with_ensure('absent') }
      end

      context 'with ensure absent and only startatboot set' do
        let(:params) { { ensure: 'absent', snmpd_service_startatboot: true } }

        it { is_expected.to contain_service('snmpd').with(ensure: 'stopped', enable: false) }
        it { is_expected.not_to contain_service('snmptrapd') }
      end

      context 'with ensure absent and no service parameter set' do
        let(:params) { { ensure: 'absent' } }

        it { is_expected.not_to contain_service('snmpd') }
        it { is_expected.not_to contain_service('snmptrapd') }
      end
    end
  end
end
