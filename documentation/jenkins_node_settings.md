# jenkins_node_settings

Update the labels and environment of an existing node through the authenticated
Jenkins CLI. The resource keeps the existing launcher, remote directory, executor
count and other node properties. Configure authentication with
`jenkins_executor_config` first. The default action is `:update`.

```ruby
jenkins_node_settings 'ci-worker' do
  labels %w(linux arm64)
  environment 'JAVA_HOME' => '/usr/lib/jvm/default-java',
              'PATH+JAVA' => '/usr/lib/jvm/default-java/bin'
end
```

The resource adds labels and merges environment variables by name. Use an
array of individual labels and a hash of string names and values. Jenkins
stores these values in node configuration, so use Jenkins credentials for
secrets. The node must already exist.

Set `purge true` to replace each supplied collection. Omitting a property
leaves it alone. An empty collection with purge enabled clears that collection,
except for labels beginning with `prsrv_`, which the cookbook preserves.

```ruby
jenkins_node_settings 'retired-builder' do
  labels %w(maintenance)
  environment({})
  purge true
end
```

Have one resource own each setting. If the resource that originally created
the node also manages its labels or environment, update that declaration to
avoid conflicting values on subsequent Chef runs.
