# @summary List the addresses in `simp_snmpd::agentaddress`, one per element
#
# An element may hold several addresses separated by commas, which is how
# snmpd reads the line, and earlier releases passed such an element through
# as it was written.
#
# @param agentaddress
#   The value of `simp_snmpd::agentaddress`.
#
# @return [Array[String[1]]]
#   Each address on its own. Empty when the parameter is unset, `absent`, or
#   an empty Array.
#
function simp_snmpd::agent_addresses (
  Optional[Variant[Array[String[1]], Enum['absent']]] $agentaddress,
) >> Array[String[1]] {
  $agentaddress ? {
    Array   => flatten($agentaddress.map |$_entry| { split($_entry, ',') }).filter |$_address| { !$_address.empty },
    default => [],
  }
}
