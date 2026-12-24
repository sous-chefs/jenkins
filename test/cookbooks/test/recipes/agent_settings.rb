include_recipe 'test::default'

file '/var/lib/jenkins/.cli-credentials' do
  content 'chef:chefadmin123'
  owner 'jenkins'
  group 'jenkins'
  mode '0600'
  sensitive true
end

jenkins_executor_config 'credential file auth' do
  timeout 300
  cli_credential_file '/var/lib/jenkins/.cli-credentials'
end

jenkins_script 'register the inbound worker once' do
  command <<~GROOVY
    import hudson.slaves.*
    import jenkins.model.Jenkins

    def controller = Jenkins.get()
    if (controller.getNode('ci-worker') == null) {
        def worker = new DumbSlave('ci-worker', '/var/lib/jenkins-agent/ci-worker', new JNLPLauncher())
        worker.setLabelString('preserved')
        worker.nodeProperties.add(new EnvironmentVariablesNodeProperty([new EnvironmentVariablesNodeProperty.Entry('KEEP', 'yes')]))
        controller.addNode(worker)
    }
    if (controller.getNode('ci-archive') == null) {
        def worker = new DumbSlave('ci-archive', '/var/lib/jenkins-agent/ci-archive', new JNLPLauncher())
        worker.setLabelString('old prsrv_pinned')
        worker.nodeProperties.add(new EnvironmentVariablesNodeProperty([new EnvironmentVariablesNodeProperty.Entry('OLD', 'discard')]))
        controller.addNode(worker)
    }
  GROOVY
end

jenkins_inbound_agent 'ci-worker' do
  controller_url 'http://localhost:8080'
  secret_file '/etc/jenkins/agent-secret'
  web_socket true
end

jenkins_node_settings 'ci-worker' do
  labels %w(linux builders)
  environment 'JAVA_HOME' => '/usr/lib/jvm/default-java'
end

jenkins_node_settings 'ci-archive' do
  labels %w(maintenance)
  environment({})
  purge true
end
