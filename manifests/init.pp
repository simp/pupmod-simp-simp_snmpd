# @summary Configures the snmpd daemon. Currently, it only uses v3 USM.
#
# A bare `include simp_snmpd` installs the net-snmp package and changes
# nothing else. Every setting below is opt in, and every one can be set,
# left alone or removed on its own:
#
# * `undef` (the default) leaves whatever is on the system as it is.
# * A value sets it.
# * `absent` removes it, where the parameter says so.
#
# This module does not own `snmpd.conf`. It edits only the lines it manages and
# leaves the rest of the file, including the package's defaults and anything an
# administrator added, alone. The `simp:defaults` compliance profile restores the
# configuration earlier versions wrote.
#
# * This module does not configure the snmptrap service.
#
# @param ensure
#   present (default) will install files and packages
#   absent  make sure they are not installed. A service whose
#   `snmpd_service_ensure`, `snmpd_service_startatboot`,
#   `trap_service_ensure` or `trap_service_startatboot` is set is stopped and
#   disabled before the package is removed.
# @param package_name
#   The net-snmp package, which is all a bare `include` installs.
# @param manage_client
#   Install the client utilities (`client_package_name`) and set the client
#   defaults in `snmp.conf` (`defVersion`, `defSecurityModel`,
#   `defSecurityLevel`, `defAuthType`, `defPrivType` and `mibdirs`).
# @param client_package_name
#   The package with the client command line utilities.
# @param package_ensure
#   If set to "latest" snmp will try to update to the latest version
#   of the package available, otherwise it will just check it is installed
# @param version
#   The version of snmp protocol to use.
#   At this time the simp_snmpd profile only manages v3, to configure
#   older versions use the snmp module directly.
# @param snmp_basedir
#   Base directory for snmp configuration files. The package owns it, so this
#   module never manages the directory itself.
# @param logfile
#  Full path to local log file for snmpd
# @param service_config
#   Location of the snmpd daemon configuration file. Only the lines this
#   module manages are edited, in place.
# @param simp_snmpd_dir
#   Directory of *.conf files which include snmpd directives, one file per view,
#   group, access and dlmod entry. Puppet manages the files that this module
#   creates in it. The directory and its `includeDir` line are added only when
#   an entry is present or `purge_simp_snmpd_dir` is set.
# @param purge_simp_snmpd_dir
#   Delete everything in `simp_snmpd_dir` that Puppet doesn't manage.  This is
#   destructive: it also removes files added by an administrator or by an
#   earlier run with different settings.
# @param include_userdir
#   If set to true the user_snmpd_dir will be created and an include directive for it
#   put in the service_config file.  This will allow users to override values in the service config
#   file or add values that are not included by the interface.  If set to false, the
#   include directive is left out and an existing user_snmpd_dir is left alone.
# @param user_snmpd_dir
#   Directory where users can include *.conf files with snmpd configuration items
#   that will be included.  This directory is not managed by simp.  Users can put
#   additional configurations files in this directory. This directory is only included
#   if include_userdir is set to true.
# @param snmpd_service_ensure
#   Set the snmpd daemon service to stopped or running. Left unset, this
#   module doesn't manage the service: configuration changes are written to
#   disk, and the running snmpd keeps its old configuration until it is
#   restarted. The service is managed if either this or
#   `snmpd_service_startatboot` is set.
# @param snmpd_service_startatboot
#   Start the snmpd service at boot. Left unset, the setting is not managed.
#
# Trap service parameters
# @param trap_service_ensure
#   Set the snmptrap daemon service to stopped or running. Left unset, the
#   service is not managed. The service is managed if either this or
#   `trap_service_startatboot` is set.
# @param trap_service_startatboot
#   Start the snmptrap service at boot. Left unset, the setting is not managed.
# @param trap_service_config
#   Location of the trap configuration file
# @param user_trapd_dir
#   Directory where users can place snmptrap configuration files.
#   This profile does not configure snmptrap but buts down a configuration file that tells
#   the snmptrap daemon to look in this directory for configuration files.
#   This directory is only created if trap_service_ensure is set to running.
#   Otherwise an existing directory is left alone.
# @param snmptrapd_options
#   Options to pass to the trap daemon on start up. Written as `OPTIONS` in
#   `/etc/sysconfig/snmptrapd`. `absent` removes the line.
#
# SNMPD Agent Parameters
# @param snmpd_options
#   The options passed to the snmpd daemon at start up. Written as `OPTIONS`
#   in `/etc/sysconfig/snmpd`. `absent` removes the line, which returns snmpd
#   to the unit's own default. The `simp:defaults` profile sends info through
#   critical to local6.
# @see man snmpd for options.
# @param agentaddress
#   An array of listening addresses for the snmpd to listen on, written as one
#   comma-separated `agentaddress` line. An element may itself hold several
#   addresses separated by commas. `absent` removes the line. An empty array
#   writes no line, as `undef` does. When it is unset, empty or `absent`, the
#   firewall rules open snmpd's default, `udp:161`.
#   This array is also used by the config/firewall.pp to open ports if iptables
#   is being used.
# @see man snmpd  in the LISTENING ADDRESSES section for more details.
# @param default_community
#   The package's `snmpd.conf` ships a `public` community: a `com2sec` line for
#   `notConfigUser` and `group` lines that put it in `notConfigGroup`. Earlier
#   releases of this module also wrote `rocommunity public` and
#   `rocommunity6 public` lines. Set this to `absent` to remove all of them.
#   Unset leaves them. (The EL10 package does not ship the first three, so
#   `absent` removes only the `rocommunity` lines there.)
# @param do_not_log_tcpwrappers
#   `dontLogTCPWrappersConnects`. This setting disables the log messages for
#   accepted connections. Denied connections will still be logged. `absent`
#   removes the line.
# @see man snmpd.conf AGENT BEHAVIOR section for more information
# @param maxgetbulkrepeats
#   Sets the maximum number of responses allowed for a single variable in a
#   getbulk request. `absent` removes the line.
# @see man snmpd.conf AGENT BEHAVIOR section for more information
# @param maxgetbulkresponses
#   Sets the maximum number of responses allowed for a getbulk request.
#   `absent` removes the line.
# @see man snmpd.conf AGENT BEHAVIOR section for more information
# @param leave_pidfile
#   Leave the pid file when snmpd exits. `absent` removes the line.
# @param service_config_perms
#   When set, the mode of `snmpd.conf` and `snmptrapd.conf`. The drop-in files
#   this module writes use it too, and `0600` when it is not set.
# @param service_config_dir_perms
#   When set, the mode of `snmp_basedir`. The `simp_snmpd_dir` and
#   `user_snmpd_dir` directories this module creates use it too, and `0750`
#   when it is not set.
# @param service_config_dir_owner
#   owner of configuration files/dirs
# @param service_config_dir_group
#   group of configuration files/dirs
# @param manage_snmpd_user
#   Set to true if you want puppet to create the user for config files
# @param manage_snmpd_group
#   Set to true if you want puppet to create the group for config files
# @param snmpd_uid
#   The uid used when creating the service_config_dir_owner. When set, snmpd
#   also drops to it with `agentuser`.
# @param snmpd_gid
#   The gid used when creating the service_config_dir_group. When set, snmpd
#   also drops to it with `agentgroup`.
#
# Settings for rsync
# @param rsync_server
#   The rsync server from which to pull the files.
# @param rsync_source
#   The source of the content to be rsync' as defined in the rsyncd.conf file on the rsync server.
# @param rsync_timeout
#   The timeout when connecting to the rsync server.
# @param rsync_dlmod
#   Whether to enable rsync to copy dlmod modules to the dlmod directory
# @param rsync_dlmod_dir
#   The full path for the directory to use for dlmod rsync.
# @param dlmods
#   Deprecated: use `dlmods_entries`. A list of modules to load into snmpd
#   from the rsync_dlmod directory. While it is set it still applies, and its
#   entries are applied after `dlmods_entries`. A `--name` entry removes the
#   module `name`.
# @param dlmods_entries
#   The modules to load into snmpd from the `rsync_dlmod` directory, each
#   mapped to its options. `{}` loads it. Each module is its own file in
#   `simp_snmpd_dir`, and does not depend on `rsync_dlmod`.
# @option dlmods_entries [Enum['present', 'absent']] :ensure
#   `absent` removes the module's file. Defaults to `present`.
# @param rsync_mibs
#   Whether to enable rsync for MIBS
# @param rsync_mibs_dir
#   The full path for the directory to rsync mibs too.  It does not
#   remove what is already there.
#
# USM/VACM parameters
# @param v3_users_hash
#   A hash of users to create for USM access. Each user name maps to a
#   `Simp_snmpd::V3user`, or to nothing (`~`) to leave a user that a lower
#   Hiera layer defines unmanaged. `ensure => absent` removes a user from snmpd.
#   Also see README for details
# @see man snmpd.conf  SNMPv3 with the User-based Security Model (USM) section
# @param view_hash
#   Hash of views to create for VACM. Each is written to its own file in
#   `simp_snmpd_dir`. `ensure => absent` removes the view's file. For each
#   entry, any `view` line of that name in `snmpd.conf`, where earlier releases
#   wrote them, is removed.
# @param group_hash
#   Hash of groups to create for VACM. Each is written to its own file in
#   `simp_snmpd_dir`. `ensure => absent` removes the group's file. For each
#   entry, any `group` line of that name in `snmpd.conf` is removed.
# @param access_hash
#   Hash of access entrys to create for VACM. Each is written to its own file
#   in `simp_snmpd_dir`. `ensure => absent` removes the entry's file. An
#   `access` line starts with the group it applies to, so for each group an
#   entry names in `groups`, any `access` line for it in `snmpd.conf` is
#   removed. An entry with `ensure => absent` must name its `groups`, so the
#   lines for them can be removed.
#
# snmp.conf access configuration default items.
# These are also used to set up view and access directives
# if specific settings are not used in the hash.
# @param defauthtype
#   The default authentication type used for clients, and for any user in
#   `v3_users_hash` that does not set `authtype`.
# @param defprivtype
#   The default privacy type used for encrypting communication when using usm,
#   and for any user in `v3_users_hash` that does not set `privtype`.
#
#   With `SHA` authentication, net-snmp extends the `AES-256` key
#   as described in draft-blumenthal-aes-usm-04. Managers that use the
#   Reeder (Cisco) extension instead, which net-snmp calls `AES-256C`,
#   derive a different key and can't talk to these users. `SHA-256` with
#   `AES-256` needs no key extension, so it is the pairing that works with
#   any manager.
#
#   Compilation fails if this, or any user's `privtype`, is not in
#   `supported_privtypes`.
# @param supported_privtypes
#   The privacy types that net-snmp on this system supports. Compilation fails
#   when `defprivtype` or a user's `privtype` in `v3_users_hash` is not in
#   this list, because snmpd would skip that user.
# @param defsecuritymodel
#   currently simp_snmpd only supports the usm security model.
# @param defsecuritylevel
#   The default security level used by the client
# @param defvacmlevel
#   The default security level for the VACM access directives.
#
# snmpd.conf system info parameters
# If the system parameters are set in the snmpd.conf files net-snmp
# sets them as not writeable and they can not be changed by an 'set' call from
# an snmpd client or manager.
# @param system_info
#   Deprecated. This parameter has no effect.
# @param location
#   sets sysLocation in snmp. `absent` removes the line.
# @param sysname
#   sets sysName in snmp. `absent` removes the line.
# @param contact
#   sets sysContact in snmp. `absent` removes the line.
# @param services
#   sets sysServices in snmp. `absent` removes the line.
#
# SIMP parameters used
# @param fips
#   Deprecated and has no effect. It only rejected `MD5` and `DES` in FIPS mode,
#   and this module no longer accepts either one.
# @param firewall
#   Whether include modules that will use agentaddress array to open ports in
#   iptables. The `simp:defaults` profile follows `simp_options::firewall`.
# @param trusted_nets
#   Networks that will be allowed to access the snmp ports opened by the firewall.
# @param syslog
# @param logrotate
#   If these variables are set then rules will be added to rsyslog to log
#   snmp messages to /var/log/snmpd.log and set up log rotation.
class simp_snmpd (
  Hash[String[1], Optional[Simp_snmpd::V3user]] $v3_users_hash = {},
  Hash                           $view_hash                 = {},
  Hash                           $group_hash                = {},
  Hash                           $access_hash               = {},
  Array[Simp_snmpd::Privtype, 1] $supported_privtypes,       # See module data
  Enum['present','absent']       $ensure                    = 'present',
  String[1]                      $package_name              = 'net-snmp',
  String[1]                      $client_package_name       = 'net-snmp-utils',
  Integer                        $version                   = 3,
  Optional[Enum['stopped', 'running']] $snmpd_service_ensure = undef,
  Optional[Boolean]              $snmpd_service_startatboot = undef,
  Optional[Enum['stopped', 'running']] $trap_service_ensure  = undef,
  Optional[Boolean]              $trap_service_startatboot  = undef,
  Boolean                        $manage_client             = false,
  Optional[Simp_snmpd::Options]  $snmpd_options             = undef,
  Optional[Simp_snmpd::Options]  $snmptrapd_options         = undef,
  Optional[Variant[Array[Pattern[/\A[^\s,]+(,[^\s,]+)*\z/]], Enum['absent']]] $agentaddress = undef,
  Optional[Enum['absent']]       $default_community         = undef,
  Optional[Enum['yes','no','absent']] $do_not_log_tcpwrappers = undef,
  Optional[Variant[Integer, Enum['absent']]] $maxgetbulkrepeats   = undef,
  Optional[Variant[Integer, Enum['absent']]] $maxgetbulkresponses = undef,
  Optional[Enum['yes','no','absent']] $leave_pidfile        = undef,
  StdLib::AbsolutePath           $snmp_basedir              = '/etc/snmp',
  StdLib::AbsolutePath           $trap_service_config       = "${simp_snmpd::snmp_basedir}/snmptrapd.conf",
  StdLib::AbsolutePath           $service_config            = "${simp_snmpd::snmp_basedir}/snmpd.conf",
  StdLib::AbsolutePath           $simp_snmpd_dir            = "${simp_snmpd::snmp_basedir}/simp_snmpd.d",
  StdLib::AbsolutePath           $user_snmpd_dir            = "${simp_snmpd::snmp_basedir}/snmpd.d",
  StdLib::AbsolutePath           $user_trapd_dir            = "${simp_snmpd::snmp_basedir}/snmptrapd.d",
  Optional[Stdlib::Filemode]     $service_config_perms      = undef,
  Optional[Stdlib::Filemode]     $service_config_dir_perms  = undef,
  String                         $service_config_dir_owner  = 'root',
  String                         $service_config_dir_group  = 'root',
  Boolean                        $include_userdir           = false,
  Boolean                        $purge_simp_snmpd_dir      = false,
  StdLib::AbsolutePath           $logfile                   = '/var/log/snmpd.log',
  Simp_snmpd::Authtype           $defauthtype               = 'SHA',
  Simp_snmpd::Privtype           $defprivtype               = 'AES',
  Simp_snmpd::Secmodel           $defsecuritymodel          = 'usm',
  Simp_snmpd::Seclevel           $defsecuritylevel          = 'authPriv',
  Simp_snmpd::Vacmlevel          $defvacmlevel              = 'priv',
  Optional[Boolean]              $system_info               = undef,
  Optional[Simp_snmpd::Text]     $location                  = undef,
  Optional[Simp_snmpd::Text]     $contact                   = undef,
  Optional[Variant[Integer, Enum['absent']]] $services   = undef,
  Optional[Simp_snmpd::Text]     $sysname                   = undef,
  String                         $rsync_source              = "snmp_${environment}_${facts['os']['name']}",
  Boolean                        $rsync_dlmod               = false,
  Boolean                        $rsync_mibs                = false,
  StdLib::AbsolutePath           $rsync_dlmod_dir           = '/usr/lib64/snmp',
  StdLib::AbsolutePath           $rsync_mibs_dir            = '/usr/share/snmp',
  Optional[Array[String]]        $dlmods                    = undef,
  Hash[String[1], Simp_snmpd::EntryOptions] $dlmods_entries = {},
  Optional[Integer]              $snmpd_gid                 = undef,
  Optional[Integer]              $snmpd_uid                 = undef,
  Boolean                        $manage_snmpd_user         = false,
  Boolean                        $manage_snmpd_group        = false,
  Simplib::Host                  $rsync_server              = simplib::lookup('simp_options::rsync::server', { 'default_value' => '127.0.0.1' }),
  Integer                        $rsync_timeout             = simplib::lookup('simp_options::rsync::timeout', { 'default_value' => 2 }),
  Boolean                        $firewall                  = false,
  Boolean                        $syslog                    = simplib::lookup('simp_options::syslog', { 'default_value' => false }),
  Boolean                        $logrotate                 = simplib::lookup('simp_options::logrotate', { 'default_value' => false }),
  Optional[Boolean]              $fips                      = undef,
  Simplib::Netlist               $trusted_nets              = simplib::lookup('simp_options::trusted_nets', { 'default_value' => ['127.0.0.1'] }),
  String                         $package_ensure            = simplib::lookup('simp_options::package_ensure', { 'default_value' => 'installed' }),
) {
  if $fips =~ NotUndef {
    deprecation('simp_snmpd::fips', 'simp_snmpd::fips is deprecated and has no effect: simp_snmpd no longer accepts MD5 or DES. Remove it from Hiera.', false)
  }

  if $system_info =~ NotUndef {
    deprecation('simp_snmpd::system_info', 'simp_snmpd::system_info is deprecated and has no effect. Remove it from Hiera.', false)
  }

  if $dlmods =~ NotUndef {
    deprecation('simp_snmpd::dlmods', "simp_snmpd::dlmods is deprecated. Use simp_snmpd::dlmods_entries, for example { 'name' => {} }, which a site can also layer and remove from.", false)
  }

  if $simp_snmpd::version == 3 { # lint:ignore:version_comparison $version is an Integer, not a version string
    include simp_snmpd::install
    include simp_snmpd::service

    if $ensure == 'present' {
      include simp_snmpd::config

      # The service class is always declared and is empty unless a service
      # parameter is set, so these relationships are safe on a bare include.
      Class['simp_snmpd::install']
      -> Class['simp_snmpd::config']
      ~> Class['simp_snmpd::service']

      if $rsync_dlmod or $rsync_mibs {
        include simp_snmpd::rsync
        Class['simp_snmpd::config'] -> Class['simp_snmpd::rsync']
      }
    }
  }
  else {
    $msg = "${module_name}: Snmp Version ${simp_snmpd::version} not supported.  This module is only used for snmp version 3 at this time. Try using the puppet-snmp module directly"
    notify { 'net-snmp version': message => $msg }
  }
}
