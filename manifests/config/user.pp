# @summary Add or remove one SNMPv3 user in snmpd's persistent file
#
# snmpd keeps its users in `/var/lib/net-snmp/snmpd.conf`. It reads
# `createUser` lines from that file when it starts and rewrites the file, with
# the finished `usmUser` lines, when it exits. So a change is only safe while
# snmpd is stopped: `simp_snmpd::config::users` stops it first.
#
# @param plan
#   What to do, from `simp_snmpd::user_plan`.
#
define simp_snmpd::config::user (
  Hash $plan,
) {
  assert_private()

  $_file = '/var/lib/net-snmp/snmpd.conf'

  # A changed user is removed first: a `createUser` for a user snmpd already
  # has is not reliably applied.
  if $plan['action'] == 'remove' or ($plan['action'] == 'create' and $plan['exists']) {
    file_line { "simp_snmpd remove user ${title}":
      ensure            => 'absent',
      path              => $_file,
      match             => simp_snmpd::usmuser_match($title),
      match_for_absence => true,
      multiple          => true,
      require           => Exec['simp_snmpd stop snmpd'],
      before            => Exec['simp_snmpd start snmpd'],
    }
    $_removed = File_line["simp_snmpd remove user ${title}"]
  }
  else {
    $_removed = []
  }

  # A `createUser` line that snmpd hasn't read yet would create the user at
  # its next start. Removing the line doesn't need snmpd stopped: a running
  # snmpd rewrites the whole file when it exits, and drops a `createUser` line
  # added while it ran.
  if $plan['absent'] == true {
    # While snmpd is being stopped for this user's removal, the line goes
    # inside the same window.
    $_stopped = $plan['action'] ? {
      'none'  => {},
      default => { 'require' => Exec['simp_snmpd stop snmpd'], 'before' => Exec['simp_snmpd start snmpd'] },
    }

    file_line { "simp_snmpd remove createUser ${title}":
      ensure            => 'absent',
      path              => $_file,
      match             => "^\\s*createUser\\s+${regexpescape($title)}\\s",
      match_for_absence => true,
      multiple          => true,
      *                 => $_stopped,
    }
  }

  if $plan['action'] == 'create' {
    file_line { "simp_snmpd create user ${title}":
      path    => $_file,
      line    => $plan['create_line'],
      match   => "^createUser ${regexpescape($title)} ",
      require => [Exec['simp_snmpd stop snmpd']] + $_removed,
      before  => Exec['simp_snmpd start snmpd'],
    }
  }
}
