# @summary The name of one VACM view, group or access entry, or one `dlmod` module
#
# The name is used in a file name under `simp_snmpd_dir`, so it can't hold a
# path separator or whitespace.
type Simp_snmpd::Name = Pattern[/\A\w[\w.-]*\z/]
