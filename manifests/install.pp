# @summary Install the net-snmp package, and the snmp user and group if asked
#
# A bare `include simp_snmpd` declares only the package.
#
class simp_snmpd::install {
  assert_private()

  unless $simp_snmpd::defprivtype in $simp_snmpd::supported_privtypes {
    fail("simp_snmpd:  Invalid default privacy type (simp_snmpd::defprivtype): ${simp_snmpd::defprivtype} is not supported by net-snmp on this system.  Use one of ${join($simp_snmpd::supported_privtypes, ', ')} (simp_snmpd::supported_privtypes).")
  }

  $_package_ensure = $simp_snmpd::ensure ? {
    'absent' => 'absent',
    default  => $simp_snmpd::package_ensure ? {
      'latest' => 'latest',
      default  => 'installed',
    },
  }

  package { $simp_snmpd::package_name:
    ensure => $_package_ensure,
  }

  if $simp_snmpd::ensure == 'present' and ($simp_snmpd::manage_snmpd_user or $simp_snmpd::manage_snmpd_group) {
    include 'simp_snmpd::install::snmpduser'
  }
}
