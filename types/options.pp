# @summary The options that go on the `OPTIONS="..."` line of a sysconfig file
#
# One line, and no double quote, which would end the value early.
type Simp_snmpd::Options = Pattern[/\A[^"\r\n]+\z/]
