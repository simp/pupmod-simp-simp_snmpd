# @summary The name of one VACM view, group or access entry, or one `dlmod` module
#
# The name is part of a file name under `simp_snmpd_dir` and one word of the
# line written to it, so it can't hold a path separator, whitespace, a double
# quote or a backslash, and can't start with `#` or `'`. Any other character is
# accepted, as it was by earlier releases.
type Simp_snmpd::Name = Pattern[/\A[^\s\/"'#\\][^\s\/"\\]*\z/]
