# AGENTS.md

This file provides guidance to AI agents when working with code in this repository.

## What this module does

`simp-simp_snmpd` is a SIMP Puppet module that configures the **Net-SNMP agent
(`snmpd`)** on Enterprise Linux with a SIMP-flavoured, **SNMPv3 USM-only**
opinion. It doesn't configure the `snmptrapd` service beyond an optional
`includeDir`, and it refuses any protocol version other than 3
(`manifests/init.pp`, `types/secmodel.pp`).

**A bare `include simp_snmpd` installs the `net-snmp` package and nothing
else.** Every other behavior is opt-in, per setting, and every setting has three
states:

| Value | Effect |
|-------|--------|
| `undef` (the default) | not managed: whatever is on the system stays |
| a value | set |
| `'absent'` (or `false`) | removed |

The previous defaults live in the `simp:defaults` compliance_engine profile
(`SIMP/compliance_profiles/`). Enforcing it with
`compliance_engine::enforcement: ['simp:defaults']` restores the 4.1.0 behavior,
including `purge_simp_snmpd_dir: true`. Site Hiera outranks the profile.

The module doesn't declare `class snmp` (puppet/snmp). It still depends on
puppet/snmp for the `snmpv3_user` fact and the `snmp::snmpv3_usm_hash` function.

## Structure

```
Class['simp_snmpd::install'] -> Class['simp_snmpd::config'] ~> Class['simp_snmpd::service']
```

(`manifests/init.pp`). `simp_snmpd::rsync` is added after `config` when
`rsync_dlmod` or `rsync_mibs` is set. The service class is always declared and is
empty unless a service parameter is set, so the relationships are safe on a bare
include.

- **`simp_snmpd` (`init.pp`)** — public class. Calls `deprecation()` for `fips`,
  `system_info` and `dlmods`. Any `version` other than 3 emits a `notify`.
- **`simp_snmpd::install`** — checks `defprivtype` against `supported_privtypes`,
  declares the package, and includes `install::snmpduser` when the config owner
  user or group is managed.
- **`simp_snmpd::config`** — everything that edits configuration:
  - single-valued `snmpd.conf` directives (`location`, `contact`, `services`,
    `sysname`, `do_not_log_tcpwrappers`, `maxgetbulk*`, `leave_pidfile`,
    `snmpd_uid`, `snmpd_gid`) and `agentaddress`, each through
    `simp_snmpd::config::setting`;
  - `default_community => absent`, which removes the packaged `com2sec`/`group`
    lines for the `public` community;
  - `snmpd_options` and `snmptrapd_options` in `/etc/sysconfig/*`;
  - one drop-in file per view, group, access rule and dlmod in
    `simp_snmpd_dir`, through `simp_snmpd::config::entry`;
  - the `includeDir` lines;
  - the optional client package and `snmp.conf` defaults;
  - removal of the stale 4.1.0 `agent.conf` and `dlmod.conf`;
  - the users (`config::users`), firewall and logging classes.
- **`simp_snmpd::service`** — `snmpd` and `snmptrapd` Services, declared only
  when the `*_service_ensure` or `*_service_startatboot` parameter is set.
- **`simp_snmpd::rsync`** — dlmod and MIB rsync. Not private.
- **`simp_snmpd::install::snmpduser`** — creates the config owner user and group
  when they aren't `root`.

### Settings (`manifests/config/setting.pp`)

One `file_line` per setting, always `require => Package[...]` for noop-safety.
`style` picks the match:

- `directive` — matches any line for the directive, so a changed value replaces it.
- `unique` — one line only (`agentaddress`): a repeated identical
  `agentaddress` line stops snmpd from starting, so stale lines are removed first.
- `entry` — one line per value (`includeDir`).
- `shell` — `KEY="value"` in `/etc/sysconfig/*`.

Keys and values are escaped with `regexpescape()`. Directive names are matched
case-insensitively, because net-snmp ignores their case.

### Where a setting is written decides whether it takes effect

net-snmp keeps the **last** value it reads for a single-valued directive
`[verified — EL8/9/10 containers]`. So `config.pp` writes those directives into
`snmpd.conf` and adds the `includeDir` lines after them, and the administrators'
directory after this module's. A drop-in file therefore never overrides a
directive set in `snmpd.conf` by this module, and an administrator's directory
still wins over both.

### Views, groups, access and dlmods

`view_hash`, `group_hash` and `access_hash` merge with `hash`, `dlmods_entries`
with `deep` (`data/common.yaml`). Each entry may carry `ensure: absent`, which
removes its file. The functions `simp_snmpd::viewlist`, `grouplist` and
`accesslist` (`lib/puppet/functions/simp_snmpd/`) return the lines of a
directive without its keyword, and `entry.pp` writes them with it.
`dlmods` is the deprecated Array form. `simp_snmpd::entries`
(`functions/entries.pp`) combines it with `dlmods_entries`, applying the Array
entries last, and a `--name` entry becomes `absent`. Never let one parameter
accept both an Array and a Hash.

### SNMPv3 users (`config/users.pp`, `config/user.pp`, `functions/user_plan.pp`)

puppet/snmp's `snmp::snmpv3_user` does `include snmp`, so this module manages
`/var/lib/net-snmp/snmpd.conf` itself `[verified — EL9 container]`:

1. `simp_snmpd::user_plan` compares each user with the `snmpv3_user` fact (hashes
   from `snmp::snmpv3_usm_hash`, and the protocols) and returns `create`,
   `remove` or `none`. Passwords not set in Hiera come from `simplib::passgen`.
2. For any change: stop snmpd if it is running, delete the user's `usmUser` line
   if needed, add a `createUser` line, then start snmpd again, unless
   `snmpd_service_ensure` is `stopped`.
3. snmpd turns `createUser` lines into `usmUser` lines when it starts. It rewrites
   `usmUser` lines when it exits, so a line deleted while snmpd runs comes back.
   That is why the user edit happens while snmpd is stopped.
4. `usmUser` lines store the user name hex-encoded (`0x736e6d70…`). Puppet can't
   hex-encode, so `simp_snmpd::usmuser_match` (Ruby) builds the regex.

Never run snmpd with `-C` in tests of this: it skips the persistent file.

### Gotchas

- **USM / SNMPv3 only.** `Secmodel` is `usm`. No community strings.
- **`MD5` and `DES` are never accepted.** `Authtype` and `Privtype` reject them.
- **Passwords can't contain a double quote or line break** (`user_plan`).
- **`${simp_snmpd_dir}` is purged only when `purge_simp_snmpd_dir` is true.** That
  deletes whatever Puppet doesn't manage there. `${user_snmpd_dir}` is the place
  for administrators' own files.
- **`manage_client` is the one Boolean toggle** (installs `net-snmp-utils`, seeds
  `snmp.conf`). It has no parameter that could carry the opt-in.
- **Unmanaged service means unactivated config.** Edits land on disk and the
  running snmpd keeps its old config until restarted. That's intended.
- **A package's file is shared config.** `/etc/snmp/snmpd.conf` is owned by
  `net-snmp` (`rpm -qf`): edit it in place, never replace it.
- **`rsync` and `install` are public; other classes call `assert_private()`.**

## The `simp_options` / `simplib::lookup` seam

`simp_options` isn't a declared dependency. `simp_options::firewall` has a module
default in `simp_options` (3.2.0+), so `firewall` is a literal `false` and the
profile restores it with `%{alias('simp_options::firewall')}`. A site that
enforces the profile needs the `simp_options` module or the key in its own Hiera.

The other keys have no `simp_options` module default, so they keep their
lookups and get no profile check:

| Parameter | Key | `default_value` |
|-----------|-----|-----------------|
| `rsync_server` | `simp_options::rsync::server` | `'127.0.0.1'` |
| `rsync_timeout` | `simp_options::rsync::timeout` | `2` |
| `syslog` | `simp_options::syslog` | `false` |
| `logrotate` | `simp_options::logrotate` | `false` |
| `trusted_nets` | `simp_options::trusted_nets` | `['127.0.0.1']` |
| `package_ensure` | `simp_options::package_ensure` | `'installed'` |

## The `simp:defaults` profile

- `SIMP/compliance_profiles/profile-simp_defaults.yaml` lists the checks and
  `checks.yaml` defines them, with IDs `simp:defaults.simp_snmpd.<param>`.
- It restores everything 4.1.0 defaulted: services, `snmpd_options`,
  `agentaddress` (localhost), `default_community: absent`, the system
  information, the getbulk limits, the users, views, groups and access rules,
  `firewall` and `purge_simp_snmpd_dir`.
- Values the bare include needs (`supported_privtypes`, the package name) stay in
  `data/common.yaml` or the code defaults.
- `spec/classes/simp_defaults_profile_spec.rb` covers enforced, overridden and
  `simp_options::firewall` contexts through `spec/fixtures/hieradata/`. Add a
  check to the profile, to `checks.yaml` and to this spec together.

## Dependencies

`metadata.json` is the source of truth for version ranges, the runtime
requirement and the supported OS matrix; don't copy them here.

- `simp/simplib` (`simplib::lookup`, `simplib::assert_optional_dependency`,
  `simplib::passgen`, the `Simplib::*` types).
- `puppet/snmp` (the `snmpv3_user` fact and `snmp::snmpv3_usm_hash`).
- `puppetlabs/stdlib` (`Stdlib::*` types, `pick()`, `deprecation()`).

Optional dependencies (`simp.optional_dependencies` in `metadata.json`), each
checked with `simplib::assert_optional_dependency` only when used:
`simp/iptables` (`config/firewall.pp`), `simp/rsyslog` and `simp/logrotate`
(`config/logging.pp`), `simp/rsync` (`rsync.pp`).

## Repository layout

- `manifests/` — classes: `init`, `install`, `config`, `service`, `rsync`;
  `install/snmpduser`; `config/{entry,setting,user,users,firewall,logging}`.
- `functions/{entries,user_plan}.pp` — Puppet-language functions.
- `lib/puppet/functions/simp_snmpd/` — Ruby functions: `accesslist`,
  `firewall_list`, `grouplist`, `viewlist`, `usmuser_match`.
- `types/` — `Authtype`, `Privtype`, `Seclevel`, `Secmodel`, `Vacmlevel`,
  `V3user`, `EntryOptions`, `Name`, `Options`, `Text`.
- `data/common.yaml` — `lookup_options` merge strategies and
  `supported_privtypes`. No other defaults.
- `SIMP/compliance_profiles/` — the `simp:defaults` profile.
- `spec/classes`, `spec/functions` — unit tests; `spec/fixtures/hieradata/` —
  profile fixtures. `spec/acceptance/` — Beaker suite, run by hand, not in CI.
- `REFERENCE.md` — generated; run `bundle exec rake strings:generate:reference`
  after changing parameters, types or functions, and `bundle exec rake
  validate:strings` to check for drift.

## Common commands

```sh
bundle install
bundle exec rake spec                       # unit tests
bundle exec rake lint                       # puppet-lint
bundle exec rake syntax
bundle exec rake metadata_lint
bundle exec rubocop lib spec
bundle exec rake strings:generate:reference
bundle exec rake pkg:check_version pkg:compare_latest_tag[,true]
bundle exec rake beaker:suites[default]     # by hand
```

## Conventions

- Keep the module **USM/SNMPv3-only**, and never accept `MD5` or `DES`.
- Every new setting is three-state and independent: `undef` leaves it alone,
  `'absent'` removes it, and nothing depends on a profile, a purge or another
  toggle. Lists are `*_entries` Hashes of `Simp_snmpd::EntryOptions`.
- Edit shared files in place and gate every editing resource on the package.
- Don't add `manage_*` toggles, and don't add `simp/compliance_engine` to
  `metadata.json`.
- `Gemfile`, `spec/spec_helper.rb` and `.github/workflows/pr_tests.yml` are
  baseline-managed (puppetsync): change them upstream.
- Match the 2-space Puppet indentation and aligned-arrow style of `init.pp`.
