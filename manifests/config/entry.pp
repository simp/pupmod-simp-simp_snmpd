# @summary Manage the drop-in file for one view, group, access or dlmod entry
#
# Each entry is its own file in `simp_snmpd_dir`, so setting, changing or
# removing one entry never touches another, or any file this module doesn't
# own.
#
# @param entry_type
#   The kind of entry. It is the directive that starts each line and the
#   start of the file name.
# @param entry_name
#   The name of the entry. It is the rest of the file name.
# @param ensure
#   `absent` removes the file.
# @param lines
#   The lines to write, without the directive.
#
define simp_snmpd::config::entry (
  Enum['view', 'group', 'access', 'dlmod'] $entry_type,
  Simp_snmpd::Name                         $entry_name,
  Enum['present', 'absent']                $ensure = 'present',
  Array[String[1]]                         $lines  = [],
) {
  assert_private()

  $_path = "${simp_snmpd::simp_snmpd_dir}/${entry_type}_${entry_name}.conf"

  if $ensure == 'absent' {
    file { $_path:
      ensure  => 'absent',
      require => Package[$simp_snmpd::package_name],
    }
  }
  else {
    $_content = $lines.map |$_line| { "${entry_type} ${_line}\n" }.join

    file { $_path:
      ensure  => 'file',
      owner   => $simp_snmpd::service_config_dir_owner,
      group   => $simp_snmpd::service_config_dir_group,
      mode    => pick($simp_snmpd::service_config_perms, '0600'),
      content => "# Managed by Puppet (simp_snmpd)\n${_content}",
      require => [Package[$simp_snmpd::package_name], File[$simp_snmpd::simp_snmpd_dir]],
    }
  }
}
