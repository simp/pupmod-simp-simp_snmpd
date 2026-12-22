# @summary Work out what one `v3_users_hash` entry needs done to snmpd
#
# Resolves the user's types and passwords, then compares them with the user
# snmpd already has (the `snmpv3_user` fact). The comparison covers the
# protocols as well as the key hashes, so changing only the authentication or
# privacy type, with the same passwords, is noticed.
#
# @param username
#   The user.
# @param settings
#   The user's entry in `simp_snmpd::v3_users_hash`.
# @param known
#   The `snmpv3_user` fact: the users snmpd already has.
#
# @return [Hash]
#   `action` is `create`, `remove` or `none`. `absent` is true for a user
#   that is to be removed, whether or not snmpd has it yet: a `createUser`
#   line left in the file would bring it back when snmpd next starts. For
#   `create` it also holds `create_line`, the `createUser` line as a
#   Sensitive.
#
function simp_snmpd::user_plan (
  Simp_snmpd::Username $username,
  Simp_snmpd::V3user   $settings,
  Hash                 $known,
) >> Hash {
  $_exists = $username in $known

  if pick($settings['ensure'], 'present') == 'absent' {
    $_remove = $_exists ? { true => 'remove', default => 'none' }
    return({ 'action' => $_remove, 'absent' => true })
  }

  $_authtype = pick($settings['authtype'], $simp_snmpd::defauthtype)
  $_privtype = pick($settings['privtype'], $simp_snmpd::defprivtype)

  unless $_privtype in $simp_snmpd::supported_privtypes {
    fail("simp_snmpd:  failed to create user ${username}.  privtype is set to '${_privtype}', which net-snmp does not support on this system.  Use one of ${join($simp_snmpd::supported_privtypes, ', ')} (simp_snmpd::supported_privtypes).")
  }

  # A missing password, or `undef`/`UNDEF`, is generated.
  $_authpass = $settings['authpass'] ? {
    Sensitive            => $settings['authpass'].unwrap,
    Undef                => simplib::passgen("snmp_auth_${username}"),
    Enum['undef','UNDEF'] => simplib::passgen("snmp_auth_${username}"),
    default              => $settings['authpass'],
  }
  $_privpass = $settings['privpass'] ? {
    Sensitive            => $settings['privpass'].unwrap,
    Undef                => simplib::passgen("snmp_priv_${username}"),
    Enum['undef','UNDEF'] => simplib::passgen("snmp_priv_${username}"),
    default              => $settings['privpass'],
  }

  # The passwords are written between double quotes on one line (a backslash is
  # doubled there, below).
  [$_authpass, $_privpass].each |$_pass| {
    if $_pass =~ /["\r\n]/ {
      fail("simp_snmpd:  the passwords for user ${username} can't contain a double quote or a line break.")
    }
  }

  $_authproto = $_authtype ? {
    'SHA-256' => 'usmHMAC192SHA256AuthProtocol',
    default   => 'usmHMACSHA1AuthProtocol',
  }
  $_privproto = $_privtype ? {
    'AES-256' => 'usmAES256PrivProtocol',
    default   => 'usmAESPrivProtocol',
  }

  if $_exists {
    $_user = $known[$username]
    $_authhash = snmp::snmpv3_usm_hash($_authtype, $_user['engine'], $_authpass)
    $_privhash = snmp::snmpv3_usm_hash($_authtype, $_user['engine'], $_privpass, $_privtype ? {
        'AES-256' => 256,
        default   => 128,
    })

    $_create = $_user['authproto'] != $_authproto or $_user['privproto'] != $_privproto or
    $_user['authhash'] != $_authhash or $_user['privhash'] != $_privhash
  }
  else {
    $_create = true
  }

  if $_create {
    # snmpd drops a single backslash inside the quoted password, so it would
    # hash a different password than the one compared above. `\\` gives one.
    $_authline = $_authpass.regsubst(/\\/, '\\\\\\\\', 'G')
    $_privline = $_privpass.regsubst(/\\/, '\\\\\\\\', 'G')

    return({
      'action'      => 'create',
      'exists'      => $_exists,
      'create_line' => Sensitive("createUser ${username} ${_authtype} \"${_authline}\" ${_privtype} \"${_privline}\""),
    })
  }

  return({ 'action' => 'none' })
}
