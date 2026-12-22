# @summary Add, change or remove the SNMPv3 users in `v3_users_hash`
#
# Replaces `snmp::snmpv3_user`, which compared only the key hashes, so a
# change of authentication or privacy type with the same passwords was missed,
# and which declared snmpd's service, its sysconfig and its main configuration
# file for itself.
#
# When any user needs a change, snmpd is stopped, the lines are edited, and
# snmpd is started again if it was running. A marker file records the stop, so
# a run that fails in between is followed by one that starts snmpd.
#
class simp_snmpd::config::users {
  assert_private()

  $_known = $facts['snmpv3_user'] ? {
    Hash    => $facts['snmpv3_user'],
    default => {},
  }

  $_plans = $simp_snmpd::v3_users_hash.filter |$_user, $_settings| { $_settings =~ NotUndef }.reduce({}) |$_memo, $_pair| {
    $_memo + { $_pair[0] => simp_snmpd::user_plan($_pair[0], $_pair[1], $_known) }
  }

  # Users snmpd needs changed, which means it is stopped while they are.
  $_todo = $_plans.filter |$_user, $_plan| { $_plan['action'] != 'none' }

  # Users that are to be removed also lose any `createUser` line, whether or
  # not snmpd has the user yet: a line left in the file would bring the user
  # back at snmpd's next start.
  $_declare = $_plans.filter |$_user, $_plan| { $_plan['action'] != 'none' or $_plan['absent'] == true }

  unless $_declare.empty {
    file { '/var/lib/net-snmp/snmpd.conf':
      ensure  => 'file',
      owner   => 'root',
      group   => 'root',
      mode    => '0600',
      require => Package[$simp_snmpd::package_name],
    }

    $_declare.each |$_user, $_plan| {
      simp_snmpd::config::user { $_user:
        plan    => $_plan,
        require => File['/var/lib/net-snmp/snmpd.conf'],
      }
    }
  }

  # Records that this module stopped a running snmpd. It is removed only once
  # snmpd is running again, so a run that fails between the stop and the
  # start leaves it, and the next run starts snmpd.
  $_marker = '/var/lib/net-snmp/simp_snmpd.restart'
  $_path   = ['/bin', '/usr/bin', '/sbin', '/usr/sbin']

  unless $_todo.empty {
    exec { 'simp_snmpd stop snmpd':
      command => "sh -c 'touch ${_marker} && systemctl stop snmpd'",
      onlyif  => 'systemctl is-active --quiet snmpd',
      path    => $_path,
      require => [Package[$simp_snmpd::package_name], File['/var/lib/net-snmp/snmpd.conf']],
    }
  }

  # Start snmpd again if this module stopped it, and only if this module isn't
  # told to keep it stopped. Declared on every run, so that a run that follows
  # a failed one restores snmpd even when no user needs a change.
  $_start = $simp_snmpd::snmpd_service_ensure ? {
    'stopped' => "rm -f ${_marker}",
    default   => "sh -c '{ systemctl is-active --quiet snmpd || systemctl start snmpd; } && rm -f ${_marker}'",
  }

  exec { 'simp_snmpd start snmpd':
    command => $_start,
    onlyif  => "test -e ${_marker}",
    path    => $_path,
    require => Package[$simp_snmpd::package_name],
  }

  unless $_todo.empty {
    Exec['simp_snmpd stop snmpd'] -> Exec['simp_snmpd start snmpd']
  }
}
