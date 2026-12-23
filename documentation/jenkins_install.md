# jenkins_install

The `package` method accepts `package_options`. The `latest` channel selects
the weekly repository, like `current`. An absolute `java` path also selects
the package service executable.

Both methods support `log_mode` (default `0755`), systemd `restart_policy`,
`restart_delay`, `start_timeout` and `stop_timeout` in seconds. Explicit
`ulimits` take precedence over an explicit `maxopenfiles` setting.
Omitted settings leave the service defaults unchanged.

For WAR installs set `manage_accounts false` to use existing accounts.
Use `war_mode` to specify file permissions and `download_retries` and
`download_retry_delay` to retry failed downloads. A changed unit triggers
a delayed restart. Set `extra_variables` to a hash of single-line values.
Keep secrets out of the service environment.
