# jenkins_configuration_as_code

Manage the default `JENKINS_HOME/jenkins.yaml` for the Jenkins Configuration
as Code plugin. Install and activate the `configuration-as-code` plugin
separately. Use a trusted document that preserves controller security.
Keep secrets outside the document using the plugin's secret sources.

```ruby
jenkins_configuration_as_code 'ci' do
  content <<~YAML
    jenkins:
      systemMessage: "Managed by Chef"
  YAML
  reload_on_change true
end
```

The default `:create` action checks for a non-empty YAML mapping. It writes
a sensitive file owned by the configured Jenkins account with mode `0600`
and no Chef backups. Only the plugin can validate plugin-specific settings.

By default Jenkins reads this file at startup. Set `reload_on_change` to
`true` to apply it immediately after changes. The plugin reloads its
configured sources. Leave `CASC_JENKINS_CONFIG` and the corresponding JVM
property unset to use this default file. Configure administrative CLI
credentials through `jenkins_executor_config` before reloading.

If a reload fails, Chef fails and leaves the file in place. Correct the
document before restarting. Use `:reload` to retry without editing the file.
The `:delete` action removes the file without changing running settings.
