# jenkins_config_backup

Copy the global `JENKINS_HOME/config.xml` to a trusted, existing directory.
The default `:create` action updates the snapshot whenever the file changes.
Use separate paths to retain different versions. Keep the directory private
and outside the Jenkins home. The file can contain sensitive values.

```ruby
jenkins_config_backup '/root/jenkins-before-upgrade.xml'
```

To recover the configuration, first stop the controller. Restore the snapshot
and start Jenkins again. Do not run `:create` against that snapshot before
restoring. The resource leaves service management to your recipe.

```ruby
jenkins_config_backup '/root/jenkins-before-upgrade.xml' do
  action :restore
end
```

Both actions reject symbolic links, malformed XML and missing security settings.
Only restore trusted snapshots from a compatible controller. The checks cannot
validate plugin configuration, permissions or credentials. Files are written
atomically with mode `0600`, owned by root for backups and the configured
Jenkins account on restore.

Keep a separate full backup of Jenkins home for disaster recovery. Jobs,
users, secrets, credentials, plugins and Configuration as Code sources are
outside this resource's scope.
