[![License](https://img.shields.io/:license-apache-blue.svg)](http://www.apache.org/licenses/LICENSE-2.0.html)
[![CII Best Practices](https://bestpractices.coreinfrastructure.org/projects/73/badge)](https://bestpractices.coreinfrastructure.org/projects/73)
[![Puppet Forge](https://img.shields.io/puppetforge/v/simp/simp_snmpd.svg)](https://forge.puppetlabs.com/simp/simp_snmpd)
[![Puppet Forge Downloads](https://img.shields.io/puppetforge/dt/simp/simp_snmpd.svg)](https://forge.puppetlabs.com/simp/simp_snmpd)
[![Build Status](https://travis-ci.org/simp/pupmod-simp-simp_snmpd.svg)](https://travis-ci.org/simp/pupmod-simp-simp_snmpd)

#### Table of Contents

1. [Description](#description)
2. [Breaking changes in 5.0.0](#breaking-changes-in-500)
3. [Breaking changes in 4.0.0](#breaking-changes-in-400)
4. [Breaking changes in 3.0.0](#breaking-changes-in-300)
5. [Setup - The basics of getting started with simp_snmp](#setup)
    * [What simp_snmp affects](#what-simp_snmp-affects)
    * [Setup requirements](#setup-requirements)
    * [Beginning with simp_snmp](#beginning-with-simp_snmp)
6. [Usage - Configuration options and additional functionality](#usage)
7. [Reference - An under-the-hood peek at what the module is doing and how](#reference)
8. [Limitations - OS compatibility, etc.](#limitations)
9. [Development - Guide for contributing to the module](#development)
    * [Acceptance Tests - Beaker env variables](#acceptance-tests)

## Description

This module is a [SIMP](https://simp-project.com) Puppet profile for setting up
SNMP v3, and USM configuration.

### This is a SIMP module

This module is a component of the [System Integrity Management Platform](https://simp-project.com),
a compliance-management framework built on Puppet.

If you find any issues, they should be submitted to our
[bug tracker](https://simp-project.atlassian.net/).


This module is designed for use within a SIMP ecosystem, but it can be used
independently.

* When included within a SIMP ecosystem, security compliance settings will be
  managed from the Puppet server.

* If used independently, all SIMP-managed security subsystems are disabled by
  default and must be explicitly opted into by administrators.  Please review
  the parameters in
  [`simp/simp_options`](https://github.com/simp/pupmod-simp-simp_options) for
  details.

This module is a simp profile module and configures snmp using version 3
with usm authentication.  To configure snmp in a different way use
puppet-snmp directly.

#TODO add tsm and configure snmp to use encryption

## Breaking changes in 5.0.0

### A bare `include` only installs the package

`include simp_snmpd` now installs `net-snmp` and does nothing else. It doesn't
manage the `snmpd` or `snmptrapd` service, change `snmpd.conf`, create users,
views, groups or access rules, or open the firewall. Set a parameter to manage
that one thing. `undef` (the default) leaves it as it is, a value sets it, and
`absent` removes it.

To get the behavior of 4.1.0 back, enforce the `simp:defaults` profile:

```yaml
compliance_engine::enforcement:
  - simp:defaults
```

The profile is in `SIMP/compliance_profiles/` and sets the parameters that
4.1.0 defaulted. This includes the destructive one: it purges
`/etc/snmp/simp_snmpd.d` of files that Puppet doesn't manage. Your own Hiera
wins over the profile, so a site that wants "like 4.1.0, but without the
purge" sets `simp_snmpd::purge_simp_snmpd_dir: false`.

`simp_snmpd::firewall` follows `simp_options::firewall` only through the
profile. A site that enforces the profile needs the `simp_options` module
installed, or `simp_options::firewall` set in its own Hiera. A site that sets
the key but doesn't enforce the profile must now set `simp_snmpd::firewall`.

With a service that this module doesn't manage, a change is written to disk but
`snmpd` keeps running with the old one. Restart it (`systemctl restart snmpd`)
to load the change.

### Configuration is edited in place

* `class snmp` is no longer declared. `snmp::*` Hiera keys and references to
  `Class['snmp']` stop applying. The puppet/snmp module is still needed for the
  `snmpv3_user` fact and the `snmp::snmpv3_usm_hash` function.
* `/etc/snmp/snmpd.conf` and `/etc/sysconfig/snmpd` are no longer replaced. Only
  the lines for the parameters you set are added, changed or removed.
* The `public` community that the `net-snmp` package ships is left alone unless
  you set `simp_snmpd::default_community: absent`.
* `simp_snmpd::agentaddress` can be `undef`, which leaves the packaged setting
  alone. An empty array writes no line, as it did before, and an element can
  hold several addresses separated by commas.
* Each view, group and access rule, and each dlmod, is its own file in
  `simp_snmpd::simp_snmpd_dir`: `view_<name>.conf`, `group_<name>.conf`,
  `access_<name>.conf` and `dlmod_<name>.conf`. Set one to `{ ensure: absent }`
  to remove it; an access rule also names its `groups`, as in
  `{ ensure: absent, groups: [readonly_group] }`. `view_hash`, `group_hash`, `access_hash` and `v3_users_hash`
  merge by name across Hiera layers.
* The settings that `agent.conf` held (`maxgetbulkrepeats`,
  `maxgetbulkresponses`, `leave_pidfile`, `snmpd_uid` and `snmpd_gid`) are
  written to `snmpd.conf`, and the line each one had in `agent.conf` is removed
  when it is set. `agent.conf` itself stays.
  Likewise `dlmod.conf`, which held every dlmod, is removed when a dlmod is set.
* Users are created, changed and removed in `/var/lib/net-snmp/snmpd.conf` by
  this module, not by `snmp::snmpv3_user`. When a user needs a change, `snmpd`
  is stopped, the file is edited, and `snmpd` is started again if it was
  running.
* A view, group or access rule set to `ensure: absent`, and
  `simp_snmpd::default_community: absent`, also remove the lines an earlier
  release wrote for them to `snmpd.conf` (`view`, `group`, `access` and
  `rocommunity public`). A user set to `ensure: absent` also loses its pending
  `createUser` line in `/var/lib/net-snmp/snmpd.conf`, whether or not `snmpd`
  has created it yet.
* `simp_snmpd::service_config_perms` and `simp_snmpd::service_config_dir_perms`
  are `undef` by default and leave the modes of `snmpd.conf`, `snmptrapd.conf`
  and `/etc/snmp` alone. When set, they change only those modes. The files and
  directories this module creates use `0600` and `0750` when they are `undef`.
* `simp_snmpd::dlmods` is deprecated. Use `simp_snmpd::dlmods_entries`, for
  example `{ 'my_module': {} }`.

### Removed algorithms and other changes

Before upgrading, change `MD5` to `SHA` or `SHA-256`, and `DES` to `AES` or
`AES-256`, in Hiera. Change the SNMP managers that log in as those users at the
same time: they can't log in until their settings match. The default users
already use `SHA` and `AES`.

Other changes:

* `/etc/snmp/simp_snmpd.d` is no longer purged by default. To keep deleting the
  files in it that Puppet doesn't manage, set
  `simp_snmpd::purge_simp_snmpd_dir: true`. This also deletes files that an
  administrator added, and the files of views, groups, access rules and dlmods
  that you no longer set.
* Each user in `simp_snmpd::v3_users_hash` must match the
  `Simp_snmpd::V3user` type. Compilation fails on a setting other than
  `ensure`, `authpass`, `privpass`, `authtype` and `privtype`, which earlier releases
  ignored. A password must be at least 8 characters. `snmp_ro: ~` still leaves
  out a default user.
* `simp_snmpd::user_snmpd_dir` is left alone when `simp_snmpd::include_userdir`
  is `false`, and `simp_snmpd::user_trapd_dir` is left alone when
  `simp_snmpd::trap_service_ensure` is `stopped`. Earlier releases removed
  them. snmpd and snmptrapd don't read the directories in that case. Delete them
  by hand if you don't want them.
* With `simp_snmpd::manage_snmpd_group`, the group is named after
  `simp_snmpd::service_config_dir_group`. Earlier releases used the name in
  `simp_snmpd::service_config_dir_owner`. If the two names differ and
  `simp_snmpd::snmpd_gid` is set, the old group still has that GID, and the new
  group can't use it. Before upgrading, give the old group an unused GID with
  `groupmod -g <unused GID> <old group>`, then change the group of any files
  that still use the old GID.
* puppetlabs/stdlib 9.2.0 or later is required.

`simp_snmpd::fips` and `simp_snmpd::system_info` are deprecated and have no
effect. Remove them from Hiera.

## Breaking changes in 4.0.0

Catalog compilation now fails when `simp_snmpd::defprivtype` or any user's
`privtype` in `simp_snmpd::v3_users_hash` is not in
`simp_snmpd::supported_privtypes`. In 4.x, the module's data lists `DES` only on
EL8: net-snmp on EL9 and later has no DES support, so snmpd skipped those users.
Before upgrading, change `DES` to `AES` (or `AES-256`) in
Hiera, including a `DES` default that every user overrides. EL8 is unaffected.

## Breaking changes in 3.0.0

The `simp_snmpd::tcpwrappers` parameter and the
`simp_snmpd::config::tcpwrappers` class have been removed. TCP Wrappers is
not available on EL8 and later, and `simp/tcpwrappers` is archived.

Remove `tcpwrappers` from any resource-style `class { 'simp_snmpd': }`
declaration; those fail to compile after the upgrade. A leftover
`simp_snmpd::tcpwrappers` Hiera key is ignored and can be removed at any time.

## Setup

### What simp_snmp Affects

A bare `include simp_snmpd` installs the `net-snmp` package. Everything else is
opt-in, per setting (see "Breaking changes in 5.0.0"). Set parameters, or
enforce the `simp:defaults` profile, to:

* Edit `snmpd.conf` and `/etc/sysconfig/snmpd` in place
* Manage the `snmpd` service
* Create SNMPv3 users, and the views, groups and access rules they use
* Optionally install the `net-snmp-utils` package and manage clients

NOTE: This module does not configure `snmptrapd`.  This module will,
default, ensure `snmptrapd` is stopped and disabled. If you decide to enable
`snmptrapd`, you must configure it manually.

### Beginning With simp_snmp

Install the `puppet-snmp` (for its `snmpv3_user` fact and `snmp::snmpv3_usm_hash`
function) and `pupmod-simp-simp_snmpd` modules. The `net-snmp`
and `net-snmp-utils` packages and their dependencies must be available through
the package manager.

## Usage


With the `simp:defaults` profile, simp_snmpd configures the snmpd daemon to
listen only on the local interface. Without it, `simp_snmpd::agentaddress` is
left alone. Set the following in hieradata to configure `snmpd` to Listen on UDP port 161
on the local interface and tcp on the interface with the ipaddress associated
with the hostname.  For more information, see the LISTENING ADDRESS section
  of the `snmpd` man page.


``` yaml
---
simp_snmpd::agentaddress:
- udp:localhost:161
- tcp:%{facts.fqdn}:161

classes:
  - simp_snmpd
```


Or, via instantiation:

``` ruby
class { simp_snmpd:
   agentaddress => ["udp:${facts['fqdn']}:161",'udp:localhost:161']
}
```

See the "Access" section for details on how the access is configured.

There are a few snmp options that can be configured directly from this
module via hiera. Other changes to the configuration can be done
by adding configuration files to the user snmpd dir. Set
`simp_snmpd::include_userdir` to true in hiera, and add configuration files
to the directory defined by `simp_snmpd::user_snmpd_dir`,
by default `/etc/snmp/snmpd.d`.

### Access

`simp_snmpd` configures access using the User-based Security Module (USM)
and View-based Access Control Model (VACM).  With the `simp:defaults` profile, it
creates two users (without it, none are created):

* `snmp_ro`:  A user with readonly access to the system information only
* `snmp_rw`:  A user with read/write access to all SNMP variables

  - Both users and access are configurable via hiera.  See the SIMP user
    guide, How To Configure SNMPD for more information.
  - User passwords are automatically generated using SIMP's passgen from the
    simplib module.  The SIMP user guide General Administration section gives
    information on where these passwords are stored.
  - To change a user's password, change `authpass` or `privpass` in
    `simp_snmpd::v3_users_hash`.  The next `puppet` run recreates the user, and
    the old password stops working.
  - Each user's `authtype` (`SHA` or `SHA-256`) and `privtype` (`AES` or
    `AES-256`) default to `simp_snmpd::defauthtype` and
    `simp_snmpd::defprivtype`, which are `SHA` and `AES`.  A `privtype` that
    isn't in `simp_snmpd::supported_privtypes` is rejected.
  - For `AES-256`, use `SHA-256` authentication if the user must work with
    any SNMP manager.  With `SHA`, net-snmp extends the `AES-256`
    key as described in draft-blumenthal-aes-usm-04, and managers that use
    the Reeder (Cisco) extension (`AES-256C` in net-snmp) can't talk to the
    user.

### Logging

If `simp_snmpd::syslog` and `simp_snmpd::logrotate` are enabled (they follow
`simp_options::syslog` and `simp_options::logrotate`), it configures rsyslog
rules to send logging to `/var/log/snmpd.log`.

This is configured via the `simp_snmpd::snmpd_options` setting, which is
written to `/etc/sysconfig/snmpd`.  These are the options sent to the snmpd
daemon on start up.  The profile sets it to log to facility 6 which will be
forwarded to the server if log forwarding is enabled.

For more information on these options see the man page for snmpcmd,
the Logging section.  `Snmpcmd` and its man pages are installed with the
`net-snmp-utils` package.

#### Turning `simp_snmpd::syslog` off with simp/rsyslog 11

simp/rsyslog 11 only purges `/etc/rsyslog.simp.d` when
`rsyslog::config::purge_rule_dir` is `true`, which the `simp:defaults` profile
sets. Without the purge, setting `simp_snmpd::syslog` back to `false` leaves
the rule this module wrote (`99_simp_local/XX_snmpd.conf`) in place, and
rsyslog keeps writing snmpd messages to the snmpd log file.

To remove it, declare it absent in Hiera:

```yaml
rsyslog::rules:
  '99_simp_local/XX_snmpd.conf':
    ensure: absent
```

This only takes effect on nodes where the `rsyslog` class is still in the
catalog, for example through `simp_rsyslog`. Elsewhere, delete the file by
hand. rsyslog reads the change at its next restart, unless
`rsyslog::restart_on_change` or the rsyslog service parameters are set.

### Firewall

If `simp_snmpd::firewall` is `true`, it will parse the
`simp_snmpd::agentaddress` list and configure iptables rules to open those
ports to the trusted nets.  If you want only the SNMP manager to be able to
access the system, set `simp_snmpd::trusted_nets` to include only the manager
systems addresses.

### SNMP System Information

`simp_snmpd` configures some basic system information: contact, location
system name, and services, in the snmpd configuration directory.  These settings
can be changed via hiera, instantiation, by creating a configuration file
in the user directory.

NOTE: If the system variables are set in a configuration file then `net-snmp`
marks them as not writable and will not allow them to be changed via `snmpset`
or other client utilities.

### SNMP Client

By default, the snmpd utilities (`snmpget`, `snmpset`, etc.) are not included.  To
include them, set `simp_snmp::manage_client` to true.

## Reference

More information is included in the SIMP User Guide under SIMP HOWTO Guides:
Configure SNMP. It includes information on copying additional MIBS and modules to
the system.

## Limitations

This is a SIMP Profile. It will not expose **all** options of the underlying
modules, only the ones that are conducive to a supported SIMP infrastructure.
If you need to do things that this module does not cover, you may need to
create your own profile or inherit this profile and extend it to meet your
needs.

SIMP Puppet modules are generally intended for use on Red Hat Enterprise Linux
and compatible distributions, such as CentOS. Please see the
[`metadata.json` file](./metadata.json) for the most up-to-date list of
supported operating systems, Puppet versions, and module dependencies.

## Development

Please read our [Contribution Guide](https://simp.readthedocs.io/en/stable/contributors_guide/index.html).

### Acceptance tests

This module includes [Beaker](https://github.com/puppetlabs/beaker) acceptance
tests using the SIMP [Beaker Helpers](https://github.com/simp/rubygem-simp-beaker-helpers).
By default the tests use [Vagrant](https://www.vagrantup.com/) with
[VirtualBox](https://www.virtualbox.org) as a back-end; Vagrant and VirtualBox
must both be installed to run these tests without modification. To execute the
tests run the following:

```shell
bundle install
bundle exec rake beaker:suites
```
Please refer to the [SIMP Beaker Helpers documentation](https://github.com/simp/rubygem-simp-beaker-helpers/blob/master/README.md)
for more information.
