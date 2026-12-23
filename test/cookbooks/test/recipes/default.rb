# Secure Jenkins controller baseline
apt_update 'update' if platform_family?('debian')

# Disable EPEL repos for EL10 - the repositories are not fully available yet in Fedora infrastructure
# epel-next-10 returns 404, epel-10 returns 503
if platform_family?('rhel') && node['platform_version'].to_i >= 10
  node.default['yum']['epel']['managed'] = false
  node.default['yum']['epel-next']['managed'] = false
end

# Install Amazon Corretto 21 LTS
# The java cookbook's corretto_install resource supports custom URLs
# This allows us to use Java 21 LTS which is not yet in the cookbook's defaults
corretto_21_version = '21.0.5.11.1'
corretto_install '21' do
  url lazy {
    arch = node['kernel']['machine'] == 'aarch64' ? 'aarch64' : 'x64'
    "https://corretto.aws/downloads/resources/#{corretto_21_version}/amazon-corretto-#{corretto_21_version}-linux-#{arch}.tar.gz"
  }
  full_version corretto_21_version
  java_home lazy {
    arch = node['kernel']['machine'] == 'aarch64' ? 'aarch64' : 'x64'
    "/usr/lib/jvm/java-21-corretto/amazon-corretto-#{corretto_21_version}-linux-#{arch}"
  }
  bin_cmds %w(jar jarsigner java javac javadoc javap jcmd jconsole jdb jdeprscan jdeps jfr jhsdb jimage jinfo jlink jmap jmod jpackage jps jrunscript jshell jstack jstat jstatd keytool rmid rmiregistry serialver)
end

jenkins_install 'default' do
  # Use a reproducible WAR on Fedora without relying on regional mirrors.
  # SHA-256 from https://updates.jenkins.io/stable/update-center.actual.json
  source 'https://repo.jenkins-ci.org/releases/org/jenkins-ci/main/jenkins-war/2.580.3/jenkins-war-2.580.3.war'
  checksum '39f69dbd41d78b050183684f81e2eb581bf032ed1c529e5d8fa8884b5fd062e2'
  java '/usr/bin/java'
  endpoint 'http://localhost:8080'
  update_center_sleep 10
  maxopenfiles 16384
  start_timeout 300
end

directory '/var/lib/jenkins/init.groovy.d' do
  owner 'jenkins'
  group 'jenkins'
  mode '0755'
  recursive true
end

execute 'reset systemd rate limit for secure controller' do
  command 'systemctl reset-failed jenkins'
  action :nothing
end

service 'restart jenkins with security enabled' do
  service_name 'jenkins'
  action :nothing
end

ruby_block 'wait for secured jenkins controller' do
  action :nothing
  block do
    require 'net/http'
    require 'uri'

    ready = false

    120.times do
      begin
        response = Net::HTTP.get_response(URI.parse('http://127.0.0.1:8080/login'))
        if %w(200 403).include?(response.code)
          ready = true
          break
        end
      rescue StandardError => e
        Chef::Log.debug("Waiting for Jenkins security bootstrap: #{e.message}")
      end

      sleep 2
    end

    raise 'Jenkins did not become reachable after security bootstrap' unless ready
  end
end

file '/var/lib/jenkins/init.groovy.d/setup-security.groovy' do
  content <<~GROOVY
    import hudson.security.FullControlOnceLoggedInAuthorizationStrategy
    import hudson.security.HudsonPrivateSecurityRealm
    import jenkins.model.Jenkins

    def instance = Jenkins.getInstance()
    def realm = new HudsonPrivateSecurityRealm(false)
    instance.setSecurityRealm(realm)

    def admin = realm.getUser('chef') ?: realm.createAccount('chef', 'chefadmin123')
    admin.setFullName('Chef Client')
    admin.save()

    def strategy = new FullControlOnceLoggedInAuthorizationStrategy()
    strategy.setAllowAnonymousRead(false)
    instance.setAuthorizationStrategy(strategy)
    instance.save()
  GROOVY
  owner 'jenkins'
  group 'jenkins'
  mode '0644'
  notifies :run, 'execute[reset systemd rate limit for secure controller]', :immediately
  notifies :restart, 'service[restart jenkins with security enabled]', :immediately
  notifies :run, 'ruby_block[wait for secured jenkins controller]', :immediately
end
