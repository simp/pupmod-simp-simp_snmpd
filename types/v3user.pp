# Settings for one user in `simp_snmpd::v3_users_hash`
#
# Every key is optional. A password that is missing, or set to `undef` or
# `UNDEF`, is generated with `simplib::passgen`. net-snmp requires passwords of
# at least 8 characters. `ensure => absent` removes the user from snmpd.
type Simp_snmpd::V3user = Struct[{
  Optional['ensure']   => Enum['present', 'absent'],
  Optional['authpass'] => Optional[Variant[Enum['undef','UNDEF'], String[8], Sensitive[String[8]]]],
  Optional['privpass'] => Optional[Variant[Enum['undef','UNDEF'], String[8], Sensitive[String[8]]]],
  Optional['authtype'] => Optional[Simp_snmpd::Authtype],
  Optional['privtype'] => Optional[Simp_snmpd::Privtype],
}]
