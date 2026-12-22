require 'spec_helper_acceptance'

# What this suite proves, in order (each context builds on the node state the
# one before left behind, like a site adopting the module step by step):
#
#   1. A noop preview with `simp:defaults` enforced on a node without net-snmp
#      reports the changes it would make and changes nothing.
#   2. A bare `include` installs the package and leaves everything else alone.
#   3. The core principle, on a real node and without the profile: a setting
#      enforced alone takes effect, stays when it's later left unset, and is
#      removed by `absent`.
#   4. Files a 4.1.0 install left behind are not touched, except the ones the
#      module now owns.
#   5. `simp:defaults`, enforced through compliance_engine, restores the 4.1.0
#      behavior: services, snmpd.conf, per-entry files, users, the purge.
#   6. Changing a user, adding and removing users, views, groups and access
#      rules.
#
# The harness installs nothing the module is responsible for. It only removes
# net-snmp, to stage the node the Sicura console previews against.
test_name 'simp_snmpd: bare include, settings enforced alone, and simp:defaults'

describe 'simp_snmpd class' do
  let(:bare_manifest) { "include 'simp_snmpd'" }

  # Allow ssh in case you need to troubleshoot once the firewall is managed.
  let(:profile_manifest) do
    <<~EOM
      iptables::listen::tcp_stateful { 'allow_sshd':
        order        => 8,
        trusted_nets => ['ALL'],
        dports       => 22,
      }

      include 'simp_snmpd'
    EOM
  end

  # The compliance_engine hiera backend comes from the `compliance_engine`
  # fixture module, which `copy_fixture_modules_to` already staged on the SUTs.
  let(:hiera_yaml) do
    {
      'version'   => 5,
      'defaults'  => { 'data_hash' => 'yaml_data', 'datadir' => 'data' },
      'hierarchy' => [
        { 'name' => 'Common', 'path' => 'common.yaml' },
        { 'name' => 'Compliance Engine', 'lookup_key' => 'compliance_engine::enforcement' },
      ],
    }
  end

  let(:conf) { '/etc/snmp/snmpd.conf' }
  let(:dropin_dir) { '/etc/snmp/simp_snmpd.d' }
  let(:walk) { '/usr/bin/snmpwalk' }
  let(:location) { 'SNMPv2-MIB::sysLocation.0 = STRING:' }

  # The same `include` on every host; hieradata is written to every host.
  def hiera_on_all(hieradata, hiera_yaml)
    hosts.each do |node|
      set_hieradata_on(node, hieradata)
      set_hiera_config_on(node, hiera_yaml)
    end
  end

  def apply_on_all(manifest, **opts)
    hosts.each { |node| apply_manifest_on(node, manifest, **opts) }
  end

  context 'in noop mode on a node without net-snmp, with simp:defaults enforced' do
    let(:noop_hieradata) do
      <<~EOH
        ---
        compliance_engine::enforcement:
          - 'simp:defaults'
        simp_options::trusted_nets: ['ALL']
      EOH
    end

    # Staging, not compensation: the preview has to work with nothing installed.
    it 'removes net-snmp so there is nothing to preview against' do
      hosts.each do |node|
        on(node, 'if rpm -q net-snmp > /dev/null; then dnf -y remove net-snmp net-snmp-utils; fi')
        on(node, 'rpm -q net-snmp', acceptable_exit_codes: [1])
      end
    end

    it 'sets the hiera data' do
      hiera_on_all(noop_hieradata, hiera_yaml)
    end

    # The preview must list what a real run would do. A package-only preview
    # would mean the config resources were never declared or failed quietly.
    it 'previews the package, the snmpd.conf edits and the users without errors' do
      hosts.each do |node|
        result = apply_manifest_on(node, bare_manifest, catch_failures: true, noop: true)
        expect(result.stdout).to match(%r{Package\[net-snmp\]/ensure.*\(noop\)})
        expect(result.stdout).to match(%r{File_line\[snmpd\.conf agentaddress\]/ensure.*\(noop\)})
        expect(result.stdout).to match(%r{File\[/etc/snmp/simp_snmpd\.d/view_systemview\.conf\]/ensure.*\(noop\)})
        expect(result.stdout).to match(%r{File_line\[simp_snmpd create user snmp_ro\]/ensure.*\(noop\)})
      end
    end

    it 'changed nothing on the node' do
      hosts.each do |node|
        on(node, 'rpm -q net-snmp', acceptable_exit_codes: [1])
        on(node, "test ! -e #{dropin_dir}")
      end
    end
  end

  context 'with a bare include' do
    it 'sets empty hiera data' do
      hiera_on_all("---\n{}\n", hiera_yaml)
    end

    it 'installs the package without errors' do
      apply_on_all(bare_manifest, catch_failures: true)
    end

    it 'is idempotent and leaves the packaged files as they are' do
      hosts.each do |node|
        before = on(node, "sha256sum #{conf} /etc/sysconfig/snmpd /etc/sysconfig/snmptrapd").stdout
        apply_manifest_on(node, bare_manifest, catch_changes: true)
        expect(on(node, "sha256sum #{conf} /etc/sysconfig/snmpd /etc/sysconfig/snmptrapd").stdout).to eq(before)
        on(node, "test ! -e #{dropin_dir}")
      end
    end

    it 'does not manage the services' do
      hosts.each do |node|
        expect(on(node, 'systemctl is-active snmpd', accept_all_exit_codes: true).stdout.strip).to eq('inactive')
        expect(on(node, 'systemctl is-enabled snmpd', accept_all_exit_codes: true).stdout.strip).to eq('disabled')
      end
    end
  end

  # Each setting below is enforced with no profile and no purge.
  {
    'location' => {
      'param' => 'location',
      'set'   => "'Lab A'",
      'line'  => 'syslocation Lab A',
      'match' => '^syslocation ',
    },
    'agentaddress' => {
      'param' => 'agentaddress',
      'set'   => "['udp:127.0.0.1:161']",
      'line'  => 'agentaddress udp:127.0.0.1:161',
      'match' => '^agentaddress ',
    },
  }.each do |name, setting|
    context "with only #{name} enforced, then unset, then absent" do
      it "sets #{name} and it takes effect" do
        hiera_on_all("---\nsimp_snmpd::#{setting['param']}: #{setting['set']}\n", hiera_yaml)
        apply_on_all(bare_manifest, catch_failures: true)
        apply_on_all(bare_manifest, catch_changes: true)
        hosts.each do |node|
          on(node, "grep -Fx '#{setting['line']}' #{conf}")
          # Nothing else was taken over.
          on(node, "test ! -e #{dropin_dir}")
          on(node, "grep -E '^(view|access)\\s' #{conf}")
        end
      end

      it "keeps #{name} when it is no longer set" do
        hiera_on_all("---\n{}\n", hiera_yaml)
        apply_on_all(bare_manifest, catch_changes: true)
        hosts.each { |node| on(node, "grep -Fx '#{setting['line']}' #{conf}") }
      end

      it "removes #{name} when it is set to absent" do
        hiera_on_all("---\nsimp_snmpd::#{setting['param']}: absent\n", hiera_yaml)
        apply_on_all(bare_manifest, catch_failures: true)
        apply_on_all(bare_manifest, catch_changes: true)
        hosts.each { |node| on(node, "grep -E '#{setting['match']}' #{conf}", acceptable_exit_codes: [1]) }
      end
    end
  end

  context 'with only the snmpd.conf mode enforced, then unset' do
    it 'sets the mode of snmpd.conf and nothing else about it' do
      hiera_on_all("---\nsimp_snmpd::service_config_perms: '0640'\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each do |node|
        expect(on(node, "stat -c %a #{conf}").stdout.strip).to eq('640')
        # The trap service is not managed, and the mode still applies.
        expect(on(node, 'stat -c %a /etc/snmp/snmptrapd.conf').stdout.strip).to eq('640')
        on(node, "grep -c '' #{conf}")
      end
    end

    it 'keeps the mode when it is no longer set' do
      hiera_on_all("---\n{}\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each do |node|
        expect(on(node, "stat -c %a #{conf}").stdout.strip).to eq('640')
        expect(on(node, 'stat -c %a /etc/snmp/snmptrapd.conf').stdout.strip).to eq('640')
      end
    end
  end

  context 'on a node a 4.1.0 install left files on' do
    it 'sets maxgetbulkrepeats, which 4.1.0 wrote to agent.conf' do
      hosts.each do |node|
        on(node, "mkdir -p #{dropin_dir}")
        on(node, "printf 'maxGetbulkRepeats 5\\nmaxGetbulkResponses 6\\n' > #{dropin_dir}/agent.conf")
        on(node, "printf 'dlmod foo /x/foo.so\\n' > #{dropin_dir}/dlmod.conf")
        on(node, "printf 'sysname admin-file\\n' > #{dropin_dir}/admin.conf")
      end
      hiera_on_all("---\nsimp_snmpd::maxgetbulkrepeats: 77\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
    end

    it 'moves the setting into snmpd.conf and removes only its line from agent.conf' do
      hosts.each do |node|
        on(node, "grep -Fx 'maxGetbulkRepeats 77' #{conf}")
        on(node, "test -f #{dropin_dir}/agent.conf")
        on(node, "grep -i '^maxGetbulkRepeats' #{dropin_dir}/agent.conf", acceptable_exit_codes: [1])
        on(node, "grep -Fx 'maxGetbulkResponses 6' #{dropin_dir}/agent.conf")
        on(node, "test -f #{dropin_dir}/dlmod.conf")
        on(node, "test -f #{dropin_dir}/admin.conf")
      end
    end
  end

  context 'on a node that already has the includeDir lines' do
    let(:include_line) { "grep -n '^includeDir /etc/snmp/simp_snmpd.d' #{conf} | head -1 | cut -d: -f1" }

    it 'adds a view, which writes the includeDir line' do
      hiera_on_all("---\nsimp_snmpd::view_hash:\n  v1:\n    included: ['.1.3.6.1.2.1.1']\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each { |node| on(node, "grep -Fx 'includeDir /etc/snmp/simp_snmpd.d' #{conf}") }
    end

    it 'writes a directive added later above the includeDir line' do
      hiera_on_all("---\nsimp_snmpd::view_hash:\n  v1:\n    included: ['.1.3.6.1.2.1.1']\nsimp_snmpd::sysname: later-name\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each do |node|
        directive = on(node, "grep -n '^sysname later-name$' #{conf} | head -1 | cut -d: -f1").stdout.strip.to_i
        include_at = on(node, include_line).stdout.strip.to_i
        expect(directive).to be > 0
        expect(directive).to be < include_at
      end
    end

    it 'writes a directive added later above the includeDir line when snmpd.conf has the header the 4.1.0 template wrote' do
      hosts.each do |node|
        # The packaged snmpd.conf has no "System Group" header and the 4.1.0
        # one has no "System contact information" header, so swap one for the other.
        on(node, "sed -i 's/^# System contact information$/# System Group/' #{conf}")
        on(node, "grep -c '^# System contact information' #{conf}", acceptable_exit_codes: [1])
        on(node, "grep -Fx '# System Group' #{conf}")
        on(node, "sed -i '/^maxGetbulkRepeats /d' #{conf}")
      end
      hiera_on_all("---\nsimp_snmpd::view_hash:\n  v1:\n    included: ['.1.3.6.1.2.1.1']\nsimp_snmpd::maxgetbulkrepeats: 77\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each do |node|
        directive = on(node, "grep -n '^maxGetbulkRepeats 77$' #{conf} | head -1 | cut -d: -f1").stdout.strip.to_i
        include_at = on(node, include_line).stdout.strip.to_i
        expect(directive).to be > 0
        expect(directive).to be < include_at
      end
    end

    it 'leaves no other value in force when snmpd.conf holds several lines for it' do
      hosts.each do |node|
        on(node, "printf 'syslocation Old\\nsyslocation Older\\n' >> #{conf}")
      end
      hiera_on_all("---\nsimp_snmpd::view_hash:\n  v1:\n    included: ['.1.3.6.1.2.1.1']\nsimp_snmpd::location: 'Lab A'\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each do |node|
        on(node, "grep -Fx 'syslocation Lab A' #{conf}")
        # No line left for snmpd to read last with another value.
        on(node, "grep -i '^syslocation' #{conf} | grep -vFx 'syslocation Lab A'", acceptable_exit_codes: [1])
      end
    end
  end

  context 'on a node whose snmpd.conf repeats the agentaddress line' do
    it 'keeps one agentaddress line, because snmpd refuses to start when an address is named twice' do
      hosts.each do |node|
        on(node, "printf 'agentaddress udp:127.0.0.1:161\\nagentaddress udp:127.0.0.1:161\\n' >> #{conf}")
      end
      hiera_on_all("---\nsimp_snmpd::agentaddress: ['udp:127.0.0.1:161']\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each do |node|
        expect(on(node, "grep -ci '^agentaddress' #{conf}").stdout.strip).to eq('1')
        on(node, "grep -Fx 'agentaddress udp:127.0.0.1:161' #{conf}")
      end
    end
  end

  context 'on a node that still has what 4.1.0 or an earlier run wrote for a user and a view' do
    it 'removes the stale createUser line and the old view line of entries now set to absent' do
      hosts.each do |node|
        on(node, "mkdir -p /var/lib/net-snmp && printf 'createUser ghost SHA \"authpassword\" AES \"privpassword\"\\n' >> /var/lib/net-snmp/snmpd.conf")
        on(node, "printf 'view oldview included .1.3.6.1.2.1.1\\nrocommunity public\\n' >> #{conf}")
      end
      hiera_on_all("---\nsimp_snmpd::v3_users_hash:\n  ghost:\n    ensure: absent\n" \
                   "simp_snmpd::view_hash:\n  oldview:\n    ensure: absent\nsimp_snmpd::default_community: absent\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each do |node|
        on(node, 'grep -E "^createUser ghost " /var/lib/net-snmp/snmpd.conf', acceptable_exit_codes: [1])
        on(node, "grep -E '^view oldview ' #{conf}", acceptable_exit_codes: [1])
        on(node, "grep -E '^rocommunity6? public' #{conf}", acceptable_exit_codes: [1])
      end
    end
  end

  context 'with simp:defaults enforced' do
    let(:profile_hieradata) do
      <<~EOH
        ---
        compliance_engine::enforcement:
          - 'simp:defaults'
        simp_options::firewall: true
        simp_options::trusted_nets: ['ALL']
        simp_snmpd::manage_client: true
        # Listen on all interfaces so the 'check remote' tests can reach the
        # daemon from the other host. Do not also list 'udp:127.0.0.1:161':
        # it overlaps the wildcard bind and snmpd fails to start (EADDRINUSE).
        simp_snmpd::agentaddress:
          - udp:161
          - tcp:161
        simp_snmpd::v3_users_hash:
          snmp_ro:
            authpass: 'KeepItSecret'
            privpass: 'KeepItSafe'
          snmp_rw:
            authpass: 'KeepItSecret'
            privpass: 'KeepItSafe'
          sha_aes256:
            authtype: 'SHA'
            privtype: 'AES-256'
            authpass: 'KeepItSecret'
            privpass: 'KeepItSafe'
          sha256_aes256:
            authtype: 'SHA-256'
            privtype: 'AES-256'
            authpass: 'KeepItSecret'
            privpass: 'KeepItSafe'
        simp_snmpd::group_hash:
          readonly_group:
            secname:
              - snmp_ro
              - sha_aes256
              - sha256_aes256
      EOH
    end

    it 'sets the hiera data' do
      hiera_on_all(profile_hieradata, hiera_yaml)
    end

    it 'applies without errors and is idempotent' do
      apply_on_all(profile_manifest, catch_failures: true)
      apply_on_all(profile_manifest, catch_changes: true)
    end

    it 'runs and enables snmpd, and leaves snmptrapd stopped and disabled as 4.1.0 did' do
      hosts.each do |node|
        on(node, 'systemctl is-active snmpd')
        on(node, 'systemctl is-enabled snmpd')
        on(node, 'systemctl is-active snmptrapd', acceptable_exit_codes: [3])
        on(node, 'systemctl is-enabled snmptrapd', acceptable_exit_codes: [1])
      end
    end

    it 'writes the 4.1.0 settings to snmpd.conf in place' do
      hosts.each do |node|
        [
          'maxGetbulkRepeats 100',
          'maxGetbulkResponses 100',
          'leave_pidfile no',
          'dontLogTCPWrappersConnects no',
          'agentaddress udp:161,tcp:161',
          "includeDir #{dropin_dir}",
        ].each { |line| on(node, "grep -Fx '#{line}' #{conf}") }
        # The packaged public community is gone, and the packaged lines the
        # module didn't touch are still there.
        on(node, "grep -E '^com2sec\\s' #{conf}", acceptable_exit_codes: [1])
        on(node, "grep -E '^syslocation ' #{conf}")
      end
    end

    it 'writes one file per view, group and access rule, and purges the rest' do
      hosts.each do |node|
        ['view_systemview', 'view_iso1', 'group_readonly_group', 'group_readwrite_group', 'access_readaccess', 'access_systemwrite'].each do |file|
          on(node, "test -f #{dropin_dir}/#{file}.conf")
        end
        # The profile restores the 4.1.0 purge: files the catalog doesn't
        # manage are removed.
        on(node, "test ! -e #{dropin_dir}/admin.conf")
        on(node, "test ! -e #{dropin_dir}/dlmod.conf")
      end
    end

    it 'returns snmp data for the users' do
      hosts.each do |node|
        ['snmp_ro', 'snmp_rw'].each do |user|
          result = on(node, "#{walk} -v 3 -l authPriv -u #{user} -a SHA -A KeepItSecret -x AES -X KeepItSafe localhost sysLocation.0")
          expect(result.stdout).to include(location)
        end
      end
    end

    { 'sha_aes256' => 'SHA', 'sha256_aes256' => 'SHA-256' }.each do |user, authtype|
      # The idempotency check above covers these users too: a hash that doesn't
      # match what net-snmp stored makes the module recreate the user, and
      # restart snmpd, on every run.
      it "returns snmp data for #{authtype}/AES-256 user #{user}" do
        hosts.each do |node|
          result = on(node, "#{walk} -v 3 -l authPriv -u #{user} -a #{authtype} -A KeepItSecret -x AES-256 -X KeepItSafe localhost sysLocation.0")
          expect(result.stdout).to include(location)
        end
      end
    end

    it 'does not work for undefined users' do
      hosts.each do |node|
        result = on(node, "#{walk} -v 3 -l authPriv -u snmp_rx -a SHA -A KeepItSecret -x AES -X KeepItSafe localhost 0", accept_all_exit_codes: true)
        expect(result.exit_code).not_to eq(0)
        expect(result.stderr).to include('Unknown user name')
      end
    end

    it 'does not answer the packaged public community' do
      hosts.each do |node|
        on(node, "#{walk} -v 2c -c public -t 2 -r 0 localhost sysLocation.0", accept_all_exit_codes: true) do |result|
          expect(result.exit_code).not_to eq(0)
        end
      end
    end

    context 'check remote' do
      hosts.each do |client|
        hosts.each do |remote|
          next if client == remote

          ['tcp', 'udp'].each do |proto|
            it "#{client} can query #{remote} over #{proto}" do
              result = on(client, "#{walk} -v 3 -l authPriv -u snmp_ro -a SHA -A KeepItSecret -x AES -X KeepItSafe #{proto}:#{remote}:161 sysLocation.0")
              expect(result.stdout).to include(location)
            end
          end
        end
      end
    end
  end

  context 'with changed credentials for existing users' do
    let(:changed_hieradata) do
      <<~EOH
        ---
        compliance_engine::enforcement:
          - 'simp:defaults'
        simp_options::firewall: true
        simp_options::trusted_nets: ['ALL']
        simp_snmpd::manage_client: true
        simp_snmpd::agentaddress:
          - udp:161
          - tcp:161
        simp_snmpd::v3_users_hash:
          snmp_ro:
            authtype: 'SHA-256'
            authpass: 'KeepItSecret'
            privpass: 'KeepItSafe'
          snmp_rw:
            authpass: 'ANewSecret'
            privpass: 'KeepItSafe'
      EOH
    end

    it 'applies the change and is idempotent' do
      hiera_on_all(changed_hieradata, hiera_yaml)
      apply_on_all(profile_manifest, catch_failures: true)
      apply_on_all(profile_manifest, catch_changes: true)
    end

    it 'keeps snmpd running' do
      hosts.each { |node| on(node, 'systemctl is-active snmpd') }
    end

    {
      'snmp_ro' => [['SHA-256', 'KeepItSecret'], ['SHA', 'KeepItSecret']],
      'snmp_rw' => [['SHA', 'ANewSecret'], ['SHA', 'KeepItSecret']],
    }.each do |user, (current, previous)|
      it "accepts the new credentials for #{user}" do
        hosts.each do |node|
          result = on(node, "#{walk} -v 3 -l authPriv -u #{user} -x AES -X KeepItSafe -a #{current[0]} -A #{current[1]} localhost sysLocation.0")
          expect(result.stdout).to include(location)
        end
      end

      it "rejects the old credentials for #{user}" do
        hosts.each do |node|
          on(node, "#{walk} -v 3 -l authPriv -u #{user} -x AES -X KeepItSafe -a #{previous[0]} -A #{previous[1]} localhost sysLocation.0", acceptable_exit_codes: [1])
        end
      end
    end
  end

  context 'with users, views, groups and access rules added and removed' do
    let(:updated_hieradata) do
      <<~EOH
        ---
        compliance_engine::enforcement:
          - 'simp:defaults'
        simp_options::firewall: true
        simp_options::trusted_nets: ['ALL']
        simp_snmpd::manage_client: true
        simp_snmpd::agentaddress:
          - udp:161
          - tcp:161
        simp_snmpd::v3_users_hash:
          snmp_ro:
            ensure: absent
          snmp_rw:
            authpass: 'ANewSecret'
            privpass: 'KeepItSafe'
          foo:
            authpass: 'KeepItSecret'
            privpass: 'KeepItSafe'
          bar:
            authpass: 'KeepItSecret'
            privpass: 'KeepItSafe'
        simp_snmpd::group_hash:
          readonly_group:
            ensure: absent
          foo_group:
            secname:
              - foo
          bar_group:
            secname:
              - bar
        simp_snmpd::access_hash:
          readaccess:
            ensure: absent
            groups:
              - readonly_group
          bar:
            view:
              read: iso1
              write: iso1
            level: priv
            groups:
              - bar_group
          foo:
            view:
              read: newsystemview
            level: auth
            groups:
              - foo_group
        simp_snmpd::view_hash:
          newsystemview:
            included:
              - '.1.3.6.1.2.1.1'
              - '.1.3.6.1.2.1.25'
      EOH
    end

    it 'applies the change and is idempotent' do
      hiera_on_all(updated_hieradata, hiera_yaml)
      apply_on_all(profile_manifest, catch_failures: true)
      apply_on_all(profile_manifest, catch_changes: true)
    end

    it 'keeps snmpd running' do
      hosts.each { |node| on(node, 'systemctl is-active snmpd') }
    end

    it 'removes the files of the entries set to absent and writes the new ones' do
      hosts.each do |node|
        ['group_readonly_group', 'access_readaccess'].each { |file| on(node, "test ! -e #{dropin_dir}/#{file}.conf") }
        ['group_foo_group', 'group_bar_group', 'access_foo', 'access_bar', 'view_newsystemview'].each do |file|
          on(node, "test -f #{dropin_dir}/#{file}.conf")
        end
      end
    end

    it 'creates user foo with read access and auth only' do
      hosts.each do |node|
        result = on(node, "#{walk} -v 3 -u foo -l authNoPriv -a SHA -A KeepItSecret localhost sysLocation.0")
        expect(result.stdout).to include(location)
      end
    end

    it 'removes the snmp_ro user' do
      hosts.each do |node|
        result = on(node, "#{walk} -v 3 -l authPriv -u snmp_ro -a SHA-256 -A KeepItSecret -x AES -X KeepItSafe localhost sysLocation.0", accept_all_exit_codes: true)
        expect(result.exit_code).not_to eq(0)
        expect(result.stderr).to include('Unknown user name')
      end
    end

    it 'keeps the users that were not removed' do
      hosts.each do |node|
        result = on(node, "#{walk} -v 3 -l authPriv -u snmp_rw -a SHA -A ANewSecret -x AES -X KeepItSafe localhost sysLocation.0")
        expect(result.stdout).to include(location)
      end
    end

    it 'lets another host query the new user' do
      hosts.each do |client|
        hosts.each do |remote|
          next if client == remote

          ['tcp', 'udp'].each do |proto|
            result = on(client, "#{walk} -v 3 -u foo -l authNoPriv -a SHA -A KeepItSecret #{proto}:#{remote}:161 sysLocation.0")
            expect(result.stdout).to include(location)
          end
        end
      end
    end
  end

  # A run that fails between the stop and the start of snmpd leaves the marker,
  # and the next run must start snmpd even when no user needs a change.
  context 'on a node where an earlier run stopped snmpd and did not start it again' do
    let(:marker) { '/var/lib/net-snmp/simp_snmpd.restart' }

    it 'starts snmpd, removes the marker, and is idempotent, with no users set' do
      hiera_on_all("---\n{}\n", hiera_yaml)
      hosts.each do |node|
        on(node, "touch #{marker} && systemctl stop snmpd")
        on(node, 'systemctl is-active snmpd', acceptable_exit_codes: [3])
      end
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each do |node|
        on(node, 'systemctl is-active snmpd')
        on(node, "test ! -e #{marker}")
      end
    end
  end

  # snmpd documents -1 as "unlimited" for the two getbulk limits and accepts any
  # integer for sysServices; the class types must not be narrower than that.
  context 'with negative values for settings snmpd accepts them for' do
    it 'writes them, is idempotent, and snmpd starts with them' do
      hiera_on_all("---\nsimp_snmpd::maxgetbulkrepeats: -1\nsimp_snmpd::maxgetbulkresponses: -1\nsimp_snmpd::services: -1\n", hiera_yaml)
      apply_on_all(bare_manifest, catch_failures: true)
      apply_on_all(bare_manifest, catch_changes: true)
      hosts.each do |node|
        ['maxGetbulkRepeats -1', 'maxGetbulkResponses -1', 'sysservices -1'].each { |line| on(node, "grep -Fx '#{line}' #{conf}") }
        on(node, 'systemctl restart snmpd')
        on(node, 'systemctl is-active snmpd')
      end
    end
  end
end
