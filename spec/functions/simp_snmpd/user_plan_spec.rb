require 'spec_helper'

describe 'simp_snmpd::user_plan' do
  on_supported_os.each do |os, os_facts|
    context "on #{os}" do
      let(:facts) { os_facts }
      let(:pre_condition) { 'include simp_snmpd' }
      let(:engine) { '0x80001f8880aabbccdd' }
      let(:settings) { { 'authpass' => 'authpassword', 'privpass' => 'privpassword' } }
      let(:authhash) { scope.call_function('snmp::snmpv3_usm_hash', ['SHA', engine, 'authpassword']) }
      let(:privhash) { scope.call_function('snmp::snmpv3_usm_hash', ['SHA', engine, 'privpassword', 128]) }
      let(:current) do
        {
          'engine'    => engine,
          'authproto' => 'usmHMACSHA1AuthProtocol',
          'authhash'  => authhash,
          'privproto' => 'usmAESPrivProtocol',
          'privhash'  => privhash,
        }
      end

      # Earlier releases took any name, such as one for a monitoring host.
      ['nagios@mon', 'svc.monitor-1', 'a:b', "o'brien", '-e1'].each do |name|
        it "accepts the user name #{name}" do
          is_expected.to run.with_params(name, settings, {}).and_return(
            'action' => 'create', 'exists' => false,
            'create_line' => sensitive("createUser #{name} SHA \"authpassword\" AES \"privpassword\"")
          )
        end
      end

      # The name is written unquoted on the createUser line, and snmpd must
      # read the same name back. It reads `DOMAIN\user` as another name, a
      # leading quote as a word that runs to the end of the line, and `-e` as
      # the engine ID option.
      ['two words', 'say"hi', '#comment', '', 'DOMAIN\\user', "'quote", '-e'].each do |name|
        it "rejects the user name #{name.inspect}" do
          is_expected.to run.with_params(name, settings, {}).and_raise_error(%r{expects})
        end
      end

      it 'creates a user snmpd does not have' do
        is_expected.to run.with_params('snmp_ro', settings, {}).and_return(
          'action' => 'create', 'exists' => false,
          'create_line' => sensitive('createUser snmp_ro SHA "authpassword" AES "privpassword"')
        )
      end

      # snmpd drops a single backslash inside the quotes of a createUser line.
      it 'doubles a backslash in a password' do
        is_expected.to run.with_params('snmp_ro', settings.merge('authpass' => 'auth\\word12', 'privpass' => 'priv\\\\word12'), {}).and_return(
          'action' => 'create', 'exists' => false,
          'create_line' => sensitive('createUser snmp_ro SHA "auth\\\\word12" AES "priv\\\\\\\\word12"')
        )
      end

      it 'does nothing for a user that already matches' do
        is_expected.to run.with_params('snmp_ro', settings, 'snmp_ro' => current).and_return('action' => 'none')
      end

      it 'recreates a user whose password changed' do
        is_expected.to run.with_params('snmp_ro', settings, 'snmp_ro' => current.merge('authhash' => '0x00')).and_return(
          'action' => 'create', 'exists' => true,
          'create_line' => sensitive('createUser snmp_ro SHA "authpassword" AES "privpassword"')
        )
      end

      it 'recreates a user whose privacy protocol changed but whose passwords did not' do
        is_expected.to run.with_params('snmp_ro', settings, 'snmp_ro' => current.merge('privproto' => 'usmDESPrivProtocol')).and_return(
          'action' => 'create', 'exists' => true,
          'create_line' => sensitive('createUser snmp_ro SHA "authpassword" AES "privpassword"')
        )
      end

      it 'removes a user set to absent' do
        is_expected.to run.with_params('snmp_ro', { 'ensure' => 'absent' }, 'snmp_ro' => current).and_return('action' => 'remove', 'absent' => true)
      end

      it 'does nothing for an absent user snmpd does not have' do
        is_expected.to run.with_params('snmp_ro', { 'ensure' => 'absent' }, {}).and_return('action' => 'none', 'absent' => true)
      end

      it 'rejects a password with a double quote' do
        is_expected.to run.with_params('snmp_ro', { 'authpass' => 'bad"password', 'privpass' => 'privpassword' }, {}).and_raise_error(%r{double quote})
      end
    end
  end
end
