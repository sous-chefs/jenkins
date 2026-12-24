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

service 'load workflow plugins' do
  service_name 'jenkins'
  action :nothing
  notifies :run, 'ruby_block[wait for secured jenkins controller]', :immediately
end

jenkins_script 'refresh Jenkins plugin catalog' do
  command <<~GROOVY
    jenkins.model.Jenkins.get().updateCenter.sites.each { site ->
      assert site.updateDirectlyNow(true).kind == hudson.util.FormValidation.Kind.OK
    }
  GROOVY
  not_if { ::File.directory?('/var/lib/jenkins/plugins/workflow-multibranch') }
end

%w(workflow-multibranch git).each do |plugin|
  jenkins_plugin plugin do
    notifies :restart, 'service[load workflow plugins]', :immediately
  end
end

jenkins_folder 'services' do
  description 'Managed builds'
end

jenkins_pipeline 'services/frontend' do
  repository 'https://example.org/project.git'
  branch '*/stable'
  script_path 'ci/Jenkinsfile'
end

jenkins_multibranch_pipeline 'services/api' do
  repository 'https://example.org/api.git'
end

jenkins_folder 'retired' do
  action :delete
end
