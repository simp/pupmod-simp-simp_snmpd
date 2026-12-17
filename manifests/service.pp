# @summary Manage the snmpd and snmptrapd services, only when asked
#
# Every configuration resource notifies this class. With neither service
# parameter set it declares nothing, so a change is written to disk and the
# running daemon keeps its old configuration until an administrator restarts
# it.
#
class simp_snmpd::service {
  assert_private()

  # With `ensure => absent` the package is removed. A service whose parameter
  # is set is stopped and disabled first: a Service that required the absent
  # package would fail, and the packaged unit goes away with it. A service
  # with neither parameter set is left alone, as everywhere else.
  $_absent = $simp_snmpd::ensure == 'absent'

  if $simp_snmpd::snmpd_service_ensure =~ NotUndef or $simp_snmpd::snmpd_service_startatboot =~ NotUndef {
    $_snmpd_ensure = $_absent ? { true => 'stopped', default => $simp_snmpd::snmpd_service_ensure }
    $_snmpd_enable = $_absent ? { true => false, default => $simp_snmpd::snmpd_service_startatboot }
    $_snmpd_order  = $_absent ? {
      true    => { 'before' => Package[$simp_snmpd::package_name] },
      default => { 'require' => Package[$simp_snmpd::package_name] },
    }

    service { 'snmpd':
      ensure     => $_snmpd_ensure,
      enable     => $_snmpd_enable,
      hasstatus  => true,
      hasrestart => true,
      *          => $_snmpd_order,
    }
  }

  if $simp_snmpd::trap_service_ensure =~ NotUndef or $simp_snmpd::trap_service_startatboot =~ NotUndef {
    $_trapd_ensure = $_absent ? { true => 'stopped', default => $simp_snmpd::trap_service_ensure }
    $_trapd_enable = $_absent ? { true => false, default => $simp_snmpd::trap_service_startatboot }
    $_trapd_order  = $_absent ? {
      true    => { 'before' => Package[$simp_snmpd::package_name] },
      default => { 'require' => Package[$simp_snmpd::package_name] },
    }

    service { 'snmptrapd':
      ensure     => $_trapd_ensure,
      enable     => $_trapd_enable,
      hasstatus  => true,
      hasrestart => true,
      *          => $_trapd_order,
    }
  }
}
