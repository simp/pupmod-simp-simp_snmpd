# @summary Set up MIBs in rsync
#
class simp_snmpd::rsync {
  simplib::assert_optional_dependency($module_name, 'simp/rsync')

  include 'rsync'

  $_downcase_os_name = downcase($facts['os']['name'])

  if $simp_snmpd::rsync_dlmod {
    file { $simp_snmpd::rsync_dlmod_dir :
      ensure => directory,
      owner  => $simp_snmpd::service_config_dir_owner,
      group  => $simp_snmpd::service_config_dir_group,
      mode   => '0750',
      before => Rsync['snmp_dlmod'],
    }

    rsync { 'snmp_dlmod':
      user         => "snmp_${environment}_${_downcase_os_name}",
      password     => simplib::passgen("snmp_${environment}_${_downcase_os_name}"),
      source       => "${simp_snmpd::rsync_source}/dlmod",
      target       => $simp_snmpd::rsync_dlmod_dir,
      server       => $simp_snmpd::rsync_server,
      timeout      => $simp_snmpd::rsync_timeout,
      delete       => true,
      preserve_acl => false,
      notify       => Class['simp_snmpd::service']
    }
  }

  # Set up MIBs in rsync
  if $simp_snmpd::rsync_mibs {
    file { $simp_snmpd::rsync_mibs_dir :
      ensure => directory,
      owner  => $simp_snmpd::service_config_dir_owner,
      group  => $simp_snmpd::service_config_dir_group,
      mode   => '0750',
      before => Rsync['snmpd_mibs'],
    }

    rsync { 'snmpd_mibs':
      user     => "snmp_${environment}_${_downcase_os_name}",
      password => simplib::passgen("snmp_${environment}_${_downcase_os_name}"),
      server   => $simp_snmpd::rsync_server,
      timeout  => $simp_snmpd::rsync_timeout,
      source   => "${simp_snmpd::rsync_source}/mibs",
      target   => $simp_snmpd::rsync_mibs_dir,
      notify   => Class['simp_snmpd::service'],
    }
  }
}
