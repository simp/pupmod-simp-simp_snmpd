# @summary Manage one setting line in a net-snmp configuration file, in place
#
# Declare it only for a parameter that is set: `undef` means "leave the line
# alone". A `value` of `absent` removes the line. Only the one line is touched,
# so the rest of the file, including anything the package or an administrator
# put there, stays as it is.
#
# @param path
#   The file to edit.
# @param key
#   The directive, or the variable name for the `shell` style.
# @param value
#   The value to write, or `absent` to remove the line.
# @param after
#   For the `directive` and `unique` styles: a regex for the line a new line
#   is inserted after, when the key has no line yet. A key that already has a
#   line is changed where it stands. With no match for this regex, the new
#   line goes at the end of the file. Use it to keep a new directive above the
#   `includeDir` lines this module adds at the end of `snmpd.conf`.
# @param style
#   * `directive`: `key value`. Replaces each line for the same key in place,
#     whatever its case, because net-snmp reads directive names
#     case-insensitively and, for a single-valued directive, the last one wins.
#     Every line for the key is set to this value, so a line further down the
#     file can't override it.
#   * `unique`: like `directive`, but never adds a second line. Use it where a
#     repeated line is an error: snmpd refuses to start when `agentaddress`
#     names the same address twice. Lines for the key with another value are
#     removed, a repeated line is reduced to the first, and the line is added
#     if it is missing.
#   * `entry`: `key value` for a directive that can repeat (`includeDir`). It
#     adds or removes only the line with this value.
#   * `shell`: `key="value"`, for a sysconfig file.
#
define simp_snmpd::config::setting (
  Stdlib::Absolutepath                            $path,
  String[1]                                       $key,
  Variant[Integer, Simp_snmpd::Text]              $value,
  Enum['directive', 'unique', 'entry', 'shell']   $style = 'directive',
  Optional[String[1]]                             $after = undef,
) {
  assert_private()

  $_key   = regexpescape($key)
  $_value = regexpescape(String($value))

  $_match = $style ? {
    'directive' => "^\\s*(?i:${_key})(\\s|\$)",
    'unique'    => "^\\s*(?i:${_key})\\s+${_value}\\s*\$",
    'entry'     => "^\\s*(?i:${_key})\\s+${_value}\\s*\$",
    default     => "^\\s*${_key}=",
  }

  $_line = $style ? {
    'shell' => "${key}=\"${value}\"",
    default => "${key} ${value}",
  }

  # Only the directives that net-snmp reads in order need a place in the file.
  # An `entry` goes at the end, and a sysconfig variable has no order.
  $_after = $style ? {
    /^(directive|unique)$/ => $after,
    default                => undef,
  }

  # file_line counts a line as in sync as soon as the exact line exists, even
  # when another line for the key holds a different value. For a directive
  # where the last line wins, that leaves the other value in force, so every
  # line for the key is set. A `unique` key has its other values removed
  # below, and an `entry` or `shell` line has no other lines to overrule it.
  $_replace_all = $style ? {
    'directive' => true,
    default     => undef,
  }

  if $value == 'absent' {
    file_line { $title:
      ensure            => 'absent',
      path              => $path,
      match             => "^\\s*(?i:${_key})(\\s|=|\$)",
      match_for_absence => true,
      multiple          => true,
      require           => Package[$simp_snmpd::package_name],
    }
  }
  else {
    if $style == 'unique' {
      # Remove every line for this key that carries a different value ...
      file_line { "${title} stale":
        ensure            => 'absent',
        path              => $path,
        match             => "^\\s*(?i:${_key})\\s++(?!${_value}\\s*\$)",
        match_for_absence => true,
        multiple          => true,
        require           => Package[$simp_snmpd::package_name],
        before            => Exec["${title} duplicates"],
      }

      # ... and keep only the first of the lines that remain. file_line counts
      # the line as in sync once one exact copy exists, so it never removes a
      # repeat. The file is rewritten in place, so its owner, mode and SELinux
      # context stay as they are.
      $_file       = shell_escape($path)
      $_awk_key    = shell_escape(downcase($key))
      $_awk_dedupe = 'tolower($1) == k && seen++ { next } { print }'
      $_awk_count  = 'tolower($1) == k { n++ } END { print n + 0 }'

      exec { "${title} duplicates":
        command  => "t=$(mktemp) && awk -v k=${_awk_key} '${_awk_dedupe}' ${_file} > \"\$t\" && cat \"\$t\" > ${_file}; rc=\$?; rm -f \"\$t\"; exit \$rc",
        onlyif   => "test -f ${_file} && test \"$(awk -v k=${_awk_key} '${_awk_count}' ${_file})\" -gt 1",
        provider => 'shell',
        path     => ['/bin', '/usr/bin'],
        require  => Package[$simp_snmpd::package_name],
        before   => File_line[$title],
      }
    }

    file_line { $title:
      path                                  => $path,
      line                                  => $_line,
      match                                 => $_match,
      multiple                              => true,
      after                                 => $_after,
      replace_all_matches_not_matching_line => $_replace_all,
      require                               => Package[$simp_snmpd::package_name],
    }
  }
}
