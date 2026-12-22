# @summary Edit the net-snmp configuration in place, for each parameter that is set
#
# Nothing here is declared for a parameter left at `undef`, and the files are
# never replaced: only the lines this module manages are added, changed or
# removed.
#
# @api private
class simp_snmpd::config {
  assert_private()

  $_package = Package[$simp_snmpd::package_name]

  # ---- snmpd.conf: single-valued directives, edited in place -------------
  #
  # net-snmp keeps the last value it reads for these, and the includeDir lines
  # below are added at the end of the file. A directive that has no line yet
  # goes under a comment header, so it stays above those includeDir lines and
  # the drop-in files only ever add to it. The packaged snmpd.conf of EL8, EL9
  # and EL10 has "System contact information"; the snmpd.conf the 4.1.0
  # template wrote has "System Group". Neither file has both, and each has
  # its header once. Without either, a new directive goes at the end of the
  # file.
  $_after = '^# (System contact information|System Group)\s*$'

  $_directives = {
    'syslocation'                => $simp_snmpd::location,
    'syscontact'                 => $simp_snmpd::contact,
    'sysservices'                => $simp_snmpd::services,
    'sysname'                    => $simp_snmpd::sysname,
    'dontLogTCPWrappersConnects' => $simp_snmpd::do_not_log_tcpwrappers,
    'maxGetbulkRepeats'          => $simp_snmpd::maxgetbulkrepeats,
    'maxGetbulkResponses'        => $simp_snmpd::maxgetbulkresponses,
    'leave_pidfile'              => $simp_snmpd::leave_pidfile,
    'agentuser'                  => $simp_snmpd::snmpd_uid,
    'agentgroup'                 => $simp_snmpd::snmpd_gid,
  }.filter |$_key, $_value| { $_value =~ NotUndef }

  $_directives.each |$_key, $_value| {
    simp_snmpd::config::setting { "snmpd.conf ${_key}":
      path  => $simp_snmpd::service_config,
      key   => $_key,
      value => $_value,
      after => $_after,
    }
  }

  # Earlier releases wrote these five directives to agent.conf in
  # simp_snmpd_dir, which is read after snmpd.conf, so a leftover line would
  # override the value written above. Remove only the line of each directive
  # managed here, and leave the file and the other lines alone: an unmanaged
  # directive keeps the value agent.conf gives it. The file only exists on a
  # node an earlier release configured, and file_line fails on a missing file,
  # so the edit runs only when the file holds the line.
  $_agent_conf = "${simp_snmpd::simp_snmpd_dir}/agent.conf"
  $_agent_keys = ['agentuser', 'agentgroup', 'maxGetbulkRepeats', 'maxGetbulkResponses', 'leave_pidfile']
  $_directives.filter |$_key, $_value| { $_key in $_agent_keys }.each |$_key, $_value| {
    $_agent_line = "^[[:space:]]*${regexpescape($_key)}[[:space:]]"

    exec { "agent.conf old ${_key}":
      command => "sed -i -E '/${_agent_line}/d' ${_agent_conf}",
      onlyif  => "grep -qE '${_agent_line}' ${_agent_conf}",
      path    => ['/bin', '/usr/bin', '/sbin', '/usr/sbin'],
      require => $_package,
    }
  }

  # A repeated agentaddress line with the same address stops snmpd from
  # starting, so keep exactly one, with all the addresses on it.
  $_agent_addresses = simp_snmpd::agent_addresses($simp_snmpd::agentaddress)

  $_agent_declared = $simp_snmpd::agentaddress == 'absent' or !$_agent_addresses.empty

  if $_agent_declared {
    $_agentaddress = $simp_snmpd::agentaddress ? {
      'absent' => 'absent',
      default  => join($_agent_addresses, ','),
    }

    simp_snmpd::config::setting { 'snmpd.conf agentaddress':
      path  => $simp_snmpd::service_config,
      key   => 'agentaddress',
      value => $_agentaddress,
      style => 'unique',
      after => $_after,
    }
  }

  # ---- The community the package ships ----------------------------------
  if $simp_snmpd::default_community == 'absent' {
    [
      '^\s*rocommunity6?\s+public(\s|$)',
      '^\s*com2sec\s+notConfigUser\s+default\s+public\s*$',
      '^\s*group\s+notConfigGroup\s+v1\s+notConfigUser\s*$',
      '^\s*group\s+notConfigGroup\s+v2c\s+notConfigUser\s*$',
    ].each |$_index, $_match| {
      file_line { "snmpd.conf default community ${_index}":
        ensure            => 'absent',
        path              => $simp_snmpd::service_config,
        match             => $_match,
        match_for_absence => true,
        multiple          => true,
        require           => $_package,
      }
    }
  }

  # ---- sysconfig OPTIONS --------------------------------------------------
  if $simp_snmpd::snmpd_options =~ NotUndef {
    simp_snmpd::config::setting { 'sysconfig snmpd OPTIONS':
      path  => '/etc/sysconfig/snmpd',
      key   => 'OPTIONS',
      value => $simp_snmpd::snmpd_options,
      style => 'shell',
    }
  }

  if $simp_snmpd::snmptrapd_options =~ NotUndef {
    simp_snmpd::config::setting { 'sysconfig snmptrapd OPTIONS':
      path  => '/etc/sysconfig/snmptrapd',
      key   => 'OPTIONS',
      value => $simp_snmpd::snmptrapd_options,
      style => 'shell',
    }
  }

  # ---- Modes of the files the package ships -------------------------------
  #
  # Only the mode, and only when it is set: these files hold the package's
  # defaults and the administrators' edits, so nothing else about them is
  # managed here.
  if $simp_snmpd::service_config_perms =~ NotUndef {
    file { $simp_snmpd::service_config:
      mode    => $simp_snmpd::service_config_perms,
      require => $_package,
    }

    file { $simp_snmpd::trap_service_config:
      mode    => $simp_snmpd::service_config_perms,
      require => $_package,
    }
  }

  if $simp_snmpd::service_config_dir_perms =~ NotUndef {
    file { $simp_snmpd::snmp_basedir:
      mode    => $simp_snmpd::service_config_dir_perms,
      require => $_package,
    }
  }

  # ---- Views, groups, access and dlmods: one drop-in file each -----------
  $_views = $simp_snmpd::view_hash.filter |$_name, $_settings| { $_settings =~ Hash }.map |$_name, $_settings| {
    $_ensure = pick($_settings['ensure'], 'present')
    $_rest   = $_settings - ['ensure']
    $_lines  = $_ensure ? {
      'absent' => [],
      default  => simp_snmpd::viewlist({ $_name => $_rest }),
    }
    [$_name, 'view', $_ensure, $_lines]
  }

  $_groups = $simp_snmpd::group_hash.filter |$_name, $_settings| { $_settings =~ Hash }.map |$_name, $_settings| {
    $_ensure = pick($_settings['ensure'], 'present')
    $_rest   = $_settings - ['ensure']
    $_lines  = $_ensure ? {
      'absent' => [],
      default  => simp_snmpd::grouplist({ $_name => $_rest }, $simp_snmpd::defsecuritymodel),
    }
    [$_name, 'group', $_ensure, $_lines]
  }

  $_accesses = $simp_snmpd::access_hash.filter |$_name, $_settings| { $_settings =~ Hash }.map |$_name, $_settings| {
    $_ensure = pick($_settings['ensure'], 'present')
    $_rest   = $_settings - ['ensure']
    $_lines  = $_ensure ? {
      'absent' => [],
      default  => simp_snmpd::accesslist({ $_name => $_rest }, $simp_snmpd::defsecuritymodel, $simp_snmpd::defvacmlevel),
    }
    [$_name, 'access', $_ensure, $_lines]
  }

  # An access line in snmpd.conf starts with its group, not with the entry's
  # name, so the line an earlier release wrote can only be found through the
  # entry's `groups`. `access_hash` merges by name and not into the entry, so a
  # site that removes an entry writes `{ ensure => absent }` and the module's
  # `groups` for it are gone. Stop there instead of leaving that line, which
  # keeps granting access, in place.
  $_access_unfindable = $simp_snmpd::access_hash.filter |$_name, $_settings| {
    $_settings =~ Hash and $_settings['ensure'] == 'absent' and ($_settings['groups'] =~ Undef or $_settings['groups'].empty)
  }.keys

  unless $_access_unfindable.empty {
    fail("simp_snmpd::access_hash: ${_access_unfindable.join(', ')} set to ensure => absent without groups. Name the groups the entry applies to, for example { ensure => absent, groups => ['readonly_group'] }, so the access lines for them are removed from snmpd.conf.")
  }

  $_dlmods = simp_snmpd::entries($simp_snmpd::dlmods_entries, pick($simp_snmpd::dlmods, [])).map |$_name, $_ensure| {
    [$_name, 'dlmod', $_ensure, ["${_name} ${simp_snmpd::rsync_dlmod_dir}/dlmod/${_name}.so"]]
  }

  # Earlier releases wrote every dlmod to dlmod.conf in simp_snmpd_dir. A
  # leftover copy would load the same modules a second time.
  unless $_dlmods.empty {
    file { "${simp_snmpd::simp_snmpd_dir}/dlmod.conf":
      ensure  => 'absent',
      require => $_package,
    }
  }

  # An entry with no lines has nothing to write.
  $_entries = ($_views + $_groups + $_accesses + $_dlmods).filter |$_entry| {
    $_entry[2] == 'absent' or !$_entry[3].empty
  }

  $_present = $_entries.filter |$_entry| { $_entry[2] == 'present' }

  # Earlier releases wrote every view, group and access line into snmpd.conf
  # itself. A line left there still grants what it always did, whether the
  # entry is changed or removed, so the lines for each managed entry are taken
  # out. An access line starts with the group, so it is found by the `groups`
  # the entry names.
  $_old_views = $simp_snmpd::view_hash.filter |$_name, $_settings| { $_settings =~ Hash }.keys.map |$_name| { ['view', $_name] }
  $_old_groups = $simp_snmpd::group_hash.filter |$_name, $_settings| { $_settings =~ Hash }.keys.map |$_name| { ['group', $_name] }
  $_old_access = $simp_snmpd::access_hash.filter |$_name, $_settings| { $_settings =~ Hash }.values.reduce([]) |$_memo, $_settings| {
    $_groups = $_settings['groups'] ? {
      Array   => $_settings['groups'],
      String  => [$_settings['groups']],
      default => [],
    }
    $_memo + $_groups.map |$_group| { ['access', $_group] }
  }

  $_old_lines = ($_old_views + $_old_groups + $_old_access).unique

  $_old_lines.each |$_old| {
    file_line { "snmpd.conf old ${_old[0]} ${_old[1]}":
      ensure            => 'absent',
      path              => $simp_snmpd::service_config,
      match             => "^\\s*(?i:${_old[0]})\\s+${regexpescape($_old[1])}\\s",
      match_for_absence => true,
      multiple          => true,
      require           => $_package,
    }
  }

  # The directory, and the line that includes it, only when something is
  # written to it or the purge is asked for.
  $_use_dir = !$_present.empty or $simp_snmpd::purge_simp_snmpd_dir

  if $_use_dir {
    $_purge_options = $simp_snmpd::purge_simp_snmpd_dir ? {
      true    => { 'recurse' => true, 'purge' => true },
      default => {},
    }

    file { $simp_snmpd::simp_snmpd_dir:
      ensure  => 'directory',
      owner   => $simp_snmpd::service_config_dir_owner,
      group   => $simp_snmpd::service_config_dir_group,
      mode    => pick($simp_snmpd::service_config_dir_perms, '0750'),
      require => $_package,
      *       => $_purge_options,
    }
  }

  $_entries.each |$_entry| {
    simp_snmpd::config::entry { "${_entry[1]} ${_entry[0]}":
      ensure     => $_entry[2],
      entry_type => $_entry[1],
      entry_name => $_entry[0],
      lines      => $_entry[3],
    }
  }

  # ---- includeDir lines ---------------------------------------------------
  #
  # net-snmp reads the last value for a single-valued directive, so these go
  # after the directives above, and the administrators' directory goes after
  # this module's.
  $_directive_refs = $_directives.keys.map |$_key| { Simp_snmpd::Config::Setting["snmpd.conf ${_key}"] } + (
    $_agent_declared ? {
      true    => [Simp_snmpd::Config::Setting['snmpd.conf agentaddress']],
      default => [],
    }
  )

  if $_use_dir {
    simp_snmpd::config::setting { 'snmpd.conf includeDir simp_snmpd_dir':
      path    => $simp_snmpd::service_config,
      key     => 'includeDir',
      value   => $simp_snmpd::simp_snmpd_dir,
      style   => 'entry',
      require => $_directive_refs,
    }
    $_after_simp = [Simp_snmpd::Config::Setting['snmpd.conf includeDir simp_snmpd_dir']]
  }
  else {
    $_after_simp = $_directive_refs
  }

  if $simp_snmpd::include_userdir {
    file { $simp_snmpd::user_snmpd_dir:
      ensure  => 'directory',
      owner   => $simp_snmpd::service_config_dir_owner,
      group   => $simp_snmpd::service_config_dir_group,
      mode    => pick($simp_snmpd::service_config_dir_perms, '0750'),
      require => $_package,
    }

    simp_snmpd::config::setting { 'snmpd.conf includeDir user_snmpd_dir':
      path    => $simp_snmpd::service_config,
      key     => 'includeDir',
      value   => $simp_snmpd::user_snmpd_dir,
      style   => 'entry',
      require => $_after_simp + [File[$simp_snmpd::user_snmpd_dir]],
    }
  }

  # ---- snmptrapd ----------------------------------------------------------
  if $simp_snmpd::trap_service_ensure == 'running' {
    file { $simp_snmpd::user_trapd_dir:
      ensure  => 'directory',
      owner   => $simp_snmpd::service_config_dir_owner,
      group   => $simp_snmpd::service_config_dir_group,
      mode    => '0750',
      require => $_package,
    }

    simp_snmpd::config::setting { 'snmptrapd.conf includeDir user_trapd_dir':
      path    => $simp_snmpd::trap_service_config,
      key     => 'includeDir',
      value   => $simp_snmpd::user_trapd_dir,
      style   => 'entry',
      require => File[$simp_snmpd::user_trapd_dir],
    }
  }

  # ---- Client defaults ------------------------------------------------------
  if $simp_snmpd::manage_client {
    $_client_conf = "${simp_snmpd::snmp_basedir}/snmp.conf"

    package { $simp_snmpd::client_package_name:
      ensure => 'installed',
    }

    # The package doesn't ship snmp.conf, and file_line needs the file to exist.
    file { $_client_conf:
      ensure  => 'file',
      replace => false,
      require => $_package,
    }

    $_client_settings = {
      'defVersion'       => $simp_snmpd::version,
      'defSecurityModel' => $simp_snmpd::defsecuritymodel,
      'defSecurityLevel' => $simp_snmpd::defsecuritylevel,
      'defAuthType'      => $simp_snmpd::defauthtype,
      'defPrivType'      => $simp_snmpd::defprivtype,
      'mibdirs'          => "/usr/share/snmp/mibs:${simp_snmpd::rsync_mibs_dir}/mibs",
    }

    $_client_settings.each |$_key, $_value| {
      simp_snmpd::config::setting { "snmp.conf ${_key}":
        path    => $_client_conf,
        key     => $_key,
        value   => $_value,
        require => File[$_client_conf],
      }
    }
  }

  # ---- SNMPv3 users -------------------------------------------------------
  # Contained, so the users are written before `simp_snmpd::service` starts
  # snmpd: snmpd only reads `createUser` lines when it starts.
  #
  # Also contained when an earlier run stopped snmpd and did not get to start
  # it, even if `v3_users_hash` is empty by now: the class starts it again.
  if !$simp_snmpd::v3_users_hash.empty or $facts['simp_snmpd_restart_pending'] == true {
    contain 'simp_snmpd::config::users'
  }

  if $simp_snmpd::firewall {
    include 'simp_snmpd::config::firewall'
  }

  if $simp_snmpd::syslog {
    include 'simp_snmpd::config::logging'
  }
}
