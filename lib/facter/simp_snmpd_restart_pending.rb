# frozen_string_literal: true

# @summary Whether `simp_snmpd` stopped snmpd and has not started it again
#
# `simp_snmpd::config::users` stops a running snmpd to change a user, and
# records the stop in a marker file until snmpd is running again. A run that
# fails in between leaves the marker, and the next run has to start snmpd even
# when no user needs a change any more. The module reads this fact to know
# that, because a catalog can't test for a file before it is compiled.
#
# The fact only reads the file's existence, so it is safe in noop mode.
#
# @return [Boolean]
Facter.add(:simp_snmpd_restart_pending) do
  confine kernel: 'Linux'

  setcode do
    File.exist?('/var/lib/net-snmp/simp_snmpd.restart')
  end
end
