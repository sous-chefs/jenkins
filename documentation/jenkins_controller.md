# jenkins_controller

Wait for the controller configured with `jenkins_executor_config` to be ready.

```ruby
jenkins_controller 'after service start' do
  wait_timeout 240
  poll_interval 2
  action :wait
end
```

The default action, `:wait`, requests `/login` under the configured endpoint.
It accepts HTTP 200 or 403 with the `X-Jenkins-Session` header. Point it at
the controller directly if your proxy removes that header or redirects logins.
Waiting does not report a change.

Each wait has a `wait_timeout` of 300 seconds by default, including connection
and read time. The default `poll_interval` is two seconds. Both values must be
positive integers. A timeout fails the Chef run.

## Safe restart

Configure CLI credentials with `jenkins_executor_config` using a credential
file or a username and API token. The controller must support safe restarts.

```ruby
jenkins_controller 'restart after plugin changes' do
  action :nothing
  wait_timeout 600
  subscribes :safe_restart, 'jenkins_plugin[greenballs]', :delayed
end
```

The `:safe_restart` action waits for a session, requests `safe-restart` via
the authenticated CLI and waits for a different session. Run it on change,
as each invocation requests a restart. The CLI uses the executor timeout.
Each readiness check has its own wait timeout. If running builds delay the
restart beyond the timeout, Chef fails and Jenkins may still restart later.

## Pause or resume scheduling

```ruby
jenkins_controller 'maintenance' do
  action :quiet_down
end
```

Use `:quiet_down` to stop scheduling new builds. Running builds continue
and the action returns without waiting for them to finish. Use `:resume`
when maintenance is complete. This also cancels quiet mode requested by
another operator. Both actions check the current state with authenticated
Groovy before changing it and use the executor timeout. Grant the configured
account permission to run administrative Groovy and CLI commands.
