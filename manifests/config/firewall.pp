# @summary Ensure that firewall rules are defined
#
# For anything in the `$listenagent` array, it will determine if ports on the
# firewall need to be opened.
#
# * Ignores any entries for `ipx` or `pvc` at this time
#   * Firewall rules will have to be set up manually if these transport
#     services are being used.
#
class simp_snmpd::config::firewall {
  assert_private()

  simplib::assert_optional_dependency($module_name, 'simp/iptables')

  # snmpd listens on udp:161 when agentaddress isn't set, is empty, or is
  # removed.
  $_addresses = simp_snmpd::agent_addresses($simp_snmpd::agentaddress)
  $_agentaddress = $_addresses.empty ? {
    true    => ['udp:161'],
    default => $_addresses,
  }

  $flist = simp_snmpd::firewall_list($_agentaddress)
  $flist.each |Array $part| {
    case $part[0] {
      'udp': {
        iptables::listen::udp { "snmp-udp-${part[1]}-${part[2]}":
          trusted_nets => $simp_snmpd::trusted_nets,
          apply_to     => $part[2],
          dports       => $part[1]
        }
      }
      'tcp': {
        iptables::listen::tcp_stateful { "snmp-tcp-${part[1]}-${part[2]}":
          trusted_nets => $simp_snmpd::trusted_nets,
          apply_to     => $part[2],
          dports       => $part[1]
        }
      }
      default: {}
    }
  }
}
