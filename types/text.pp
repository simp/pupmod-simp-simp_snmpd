# @summary The value of one line in a net-snmp configuration file
#
# One line only: a newline would let a value add configuration directives.
type Simp_snmpd::Text = Pattern[/\A[^\r\n]+\z/]
