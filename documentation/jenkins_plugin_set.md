# jenkins_plugin_set

Install a group of Jenkins plugins. Declare the controller and configure its credentials with `jenkins_executor_config` first.

## Online installation

The default `:install` action validates the entire request before delegating each entry to [jenkins_plugin](jenkins_plugin.md). Latest installs use the existing authenticated CLI and Update Center. When specifying an exact version, list the dependencies explicitly. The resource does not restart Jenkins or remove unlisted plugins.

```ruby
jenkins_plugin_set 'controller' do
  plugins(
    'configuration-as-code' => :latest,
    'git' => :latest,
    'workflow-aggregator' => :latest
  )
end
```

Alternatively, supply the absolute path to a managed text file on the controller.

```ruby
jenkins_plugin_set 'controller' do
  manifest '/etc/jenkins/plugins.txt'
end
```

Use one plugin ID per line. Bare IDs and `id:latest` select the current release. Empty lines and comment lines are ignored. Duplicate IDs, empty versions and URLs are rejected.

```text
# Controller plugins
greenballs
git:5.4.1
workflow-aggregator:latest
```

## Version locking and compatibility

Run `:lock` on a trusted installation to record all the plugin archives in the controller's plugins directory, including installed dependencies. Set `offline_dir` to snapshot a different directory of trusted archives. The lock contains each plugin ID, exact version and SHA-256 digest. The parent of `lockfile` must exist.

```ruby
jenkins_plugin_set 'production snapshot' do
  lockfile '/etc/jenkins/plugins.lock.json'
  core_version '2.580.3'
  action :lock
end
```

Review the generated JSON and distribute it independently of the archives. Run `:validate` against a trusted copy of the lock before deployment. Avoid regenerating it on the target because that would accept changes to the input files.

```ruby
jenkins_plugin_set 'check release' do
  lockfile '/etc/jenkins/plugins.lock.json'
  offline_dir '/srv/jenkins/plugins'
  core_version '2.580.3'
  action :validate
end
```

Each locked plugin must have exactly one `ID.jpi` or `ID.hpi` archive. Validation checks SHA-256, plugin identity and version, the minimum controller version declared by each plugin and the required dependency versions. Supply the target controller version as `core_version`. Optional dependencies are checked if included. Comparisons support numeric versions and Jenkins incremental build numbers. The check does not contact Jenkins or evaluate unlisted plugins, disabled flags, or runtime behaviour.

## Offline installation

Provide a trusted lockfile, the target controller version and the local directory containing the corresponding archives. Keep the controller stopped during the installation. Ensure its home directory, user and group already exist. Set these with `jenkins_executor_config` if they differ from the defaults.

```ruby
jenkins_plugin_set 'offline controller' do
  lockfile '/etc/jenkins/plugins.lock.json'
  offline_dir '/srv/jenkins/plugins'
  core_version '2.580.3'
  action :install
end
```

This checks the entire lock before copying any archives. It needs no CLI credentials, network or running controller. Chef uses each locked digest to skip unchanged files and copies updates atomically per plugin. New archives use `.jpi`. Existing `.hpi` destinations are preserved. Unlisted plugins are left alone. Start Jenkins after installation to load the plugins.
