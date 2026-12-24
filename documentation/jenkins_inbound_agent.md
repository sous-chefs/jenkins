# jenkins_inbound_agent

Manage a Linux systemd service for an existing inbound Jenkins node. Register
the node on the controller first. On the worker, install Java and the matching
`agent.jar` from your trusted controller and create a dedicated service account.
Provision its inbound secret as a file readable only by that account. The
service passes the file path to Remoting using `-secret @file`.

```ruby
jenkins_inbound_agent 'builder-1' do
  controller_url 'https://ci.example.org/jenkins/'
  secret_file '/etc/jenkins/secrets/builder-1'
  web_socket true
  action [:create, :enable, :start]
end
```

The resource name is the controller's node name. Use letters, digits, dots,
hyphens or underscores and start with a letter or digit. Supply an HTTPS
`controller_url` without credentials, query or fragment. Loopback HTTP is
also accepted. Set `web_socket true` to use the controller's HTTP endpoint
instead of its separate inbound TCP port. The default is false.

| Property | Default |
| --- | --- |
| `java_path` | `/usr/bin/java` |
| `agent_jar` | `/opt/jenkins/agent.jar` |
| `work_dir` | `/var/lib/jenkins-agent/<agent_name>` |
| `user`, `group` | `jenkins` |

Use absolute paths without whitespace. The default action `:create` manages the
unit and work directory only. Use `:enable`, `:start`, `:stop`, `:disable` and
`:restart` to manage the service. Restart a running agent when changing the
unit, JAR or secret. The `:delete` action stops and disables the service and
removes the unit, leaving the working data and credentials in place.
