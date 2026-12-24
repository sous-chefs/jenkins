include_recipe 'test::default'

jenkins_executor_config 'username password auth' do
  timeout 300
  cli_username 'chef'
  cli_password 'chefadmin123'
end

file "#{Chef::Config[:file_cache_path]}/secure-smoke-job.xml" do
  content <<~XML
    <?xml version='1.1' encoding='UTF-8'?>
    <project>
      <actions/>
      <description>Secure smoke job</description>
      <keepDependencies>false</keepDependencies>
      <properties/>
      <scm class="hudson.scm.NullSCM"/>
      <canRoam>true</canRoam>
      <disabled>false</disabled>
      <blockBuildWhenDownstreamBuilding>false</blockBuildWhenDownstreamBuilding>
      <blockBuildWhenUpstreamBuilding>false</blockBuildWhenUpstreamBuilding>
      <triggers/>
      <concurrentBuild>false</concurrentBuild>
      <builders>
        <hudson.tasks.Shell>
          <command>echo secure username password</command>
        </hudson.tasks.Shell>
      </builders>
      <publishers/>
      <buildWrappers/>
    </project>
  XML
  mode '0644'
end

jenkins_script 'write username password marker' do
  command <<~GROOVY
    import jenkins.model.Jenkins

    def marker = new File(Jenkins.getInstance().getRootDir(), 'chef-script-marker.txt')
    marker.text = 'username-password'
  GROOVY
  action :execute
end

jenkins_user 'random-bob' do
  full_name 'Random Bob'
  password 'randompassword123'
end

jenkins_job 'secure-smoke' do
  config "#{Chef::Config[:file_cache_path]}/secure-smoke-job.xml"
end

jenkins_plugin 'greenballs'

service 'restart jenkins after username password plugin install' do
  service_name 'jenkins'
  action :restart
end

jenkins_controller 'after plugin install' do
  wait_timeout 240
  action :wait
end

jenkins_configuration_as_code 'staged controller' do
  content "jenkins:\n  systemMessage: Managed by Chef\n"
end

jenkins_config_backup '/root/jenkins-snapshot.xml'
