# Build the regular expression that finds one user's `usmUser` line in
# `/var/lib/net-snmp/snmpd.conf`.
#
# snmpd writes a user as
# `usmUser 1 3 <engine ID> <name> <security name> NULL <auth OID> <auth key> <priv OID> <priv key> ""`.
# It writes the name as a hex string (`0x736e6d705f726f` for `snmp_ro`), and
# the `snmpv3_user` fact accepts a quoted name as well, so this matches both.
#
Puppet::Functions.create_function(:'simp_snmpd::usmuser_match') do
  # @param username
  #   The SNMPv3 user name.
  #
  # @return
  #   A regular expression, as a String, for use as a `file_line` `match`.
  dispatch :usmuser_match do
    param 'String[1]', :username
    return_type 'String'
  end

  def usmuser_match(username)
    hex = username.unpack1('H*')
    "^usmUser\\s+\\S+\\s+\\S+\\s+\\S+\\s+(?:(?i:0x#{hex})(?:00)?|\"?#{Regexp.escape(username)}\"?)\\s"
  end
end
