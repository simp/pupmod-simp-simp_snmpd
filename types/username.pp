# @summary The name of one SNMPv3 user
#
# The name is written, unquoted, on the `createUser` line that snmpd reads, so
# it has to be a name snmpd reads back as the same string. It can't hold
# whitespace, a double quote or a backslash, can't start with `#` (a comment)
# or `'` (which opens a quoted word that runs to the end of the line), and
# can't be `-e`, which snmpd reads as the engine ID option. Any other
# character is accepted.
type Simp_snmpd::Username = Pattern[/\A(?!-e\z)[^\s"'#\\][^\s"\\]*\z/]
