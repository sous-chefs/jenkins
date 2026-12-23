#
# Cookbook:: jenkins
# Resource:: install
#
# Author: AJ Christensen <aj@junglist.gen.nz>
# Author: Doug MacEachern <dougm@vmware.com>
# Author: Fletcher Nichol <fnichol@nichol.ca>
# Author: Seth Chisamore <schisamo@chef.io>
# Author: Guilhem Lettron <guilhem.lettron@youscribe.com>
# Author: Seth Vargo <sethvargo@gmail.com>
#
# Copyright:: 2010-2016, VMware, Inc.
# Copyright:: 2013-2016, Youscribe
# Copyright:: 2012-2019, Chef Software, Inc.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

unified_mode true

resource_name :jenkins_install
provides :jenkins_install

include Jenkins::Helper

property :install_method, String,
  equal_to: %w(package war),
  default: lazy { platform_family?('debian', 'rhel', 'amazon') ? 'package' : 'war' },
  description: 'Installation method - package or war'

property :version, String,
  description: 'Version of Jenkins to install'

property :channel, String,
  equal_to: %w(stable current latest),
  default: 'stable',
  description: 'Release channel to use'

property :mirror, String,
  default: 'https://get.jenkins.io',
  description: 'Mirror to download Jenkins from'

property :source, String,
  description: 'Full URL to Jenkins WAR file'

property :checksum, String,
  description: 'SHA-256 checksum of the WAR file'

property :java, String,
  default: lazy { default_java_path },
  description: 'Path to the Java executable used to launch Jenkins and the CLI'

property :jvm_options, String,
  default: '-Djenkins.install.runSetupWizard=false',
  description: 'JVM options to pass to Jenkins'

property :jenkins_args, String,
  description: 'Additional Jenkins arguments'

property :user, String,
  default: 'jenkins',
  description: 'User to run Jenkins as'

property :group, String,
  default: 'jenkins',
  description: 'Group to run Jenkins under'

property :mode, String,
  default: '0755',
  description: 'Directory mode for Jenkins directories'

property :use_system_accounts, [true, false],
  default: true,
  description: 'Create user/group as system accounts'

property :home, String,
  default: '/var/lib/jenkins',
  description: 'Jenkins home directory'

property :log_directory, String,
  default: '/var/log/jenkins',
  description: 'Jenkins log directory'

property :listen_address, String,
  default: '0.0.0.0',
  description: 'Address to bind Jenkins to'

property :port, Integer,
  default: 8080,
  description: 'Port Jenkins listens on'

property :endpoint, String,
  default: lazy { |r| "http://localhost:#{r.port}" },
  description: 'Controller endpoint used by subsequent Jenkins resources'

property :maxopenfiles, Integer,
  default: 8192,
  description: 'Maximum number of open files'

property :ulimits, Hash,
  description: 'Ulimits for the Jenkins process'

property :repository_name, String,
  description: 'Name of the package repository'

property :repository, String,
  description: 'URL of the package repository'

property :repository_key, String,
  description: 'GPG key URL for the repository'

property :repository_keyserver, String,
  description: 'Keyserver to use for repository key'

property :extra_variables, Hash,
  default: {},
  description: 'Extra environment variables'

property :update_center_mirror, String,
  default: 'https://updates.jenkins.io',
  description: 'Mirror used for update center metadata'

property :update_center_channel, String,
  default: 'stable',
  description: 'Update center channel used for plugin metadata'

property :update_center_sleep, Integer,
  default: 5,
  description: 'Seconds to wait after posting update center metadata to Jenkins'

property :package_options, [Array, String]
property :manage_accounts, [true, false], default: true
property :log_mode, String, regex: /\A0[0-7]{3}\z/, default: '0755'
property :war_mode, String, regex: /\A0[0-7]{3}\z/
property :restart_policy, String, equal_to: %w(no always on-failure on-success on-abnormal on-abort on-watchdog)
%i(restart_delay start_timeout stop_timeout download_retries download_retry_delay).each do |key|
  property key, Integer, callbacks: { 'must be nonnegative' => proc { |v| v >= 0 } }
end

action :install do
  persist_runtime_configuration

  case new_resource.install_method
  when 'package'
    install_package
  when 'war'
    install_war
  end
end

action_class do
  def install_package
    case node['platform_family']
    when 'debian'
      package %w(apt-transport-https fontconfig)

      apt_repository computed_repository_name do
        uri          computed_repository
        distribution 'binary/'
        key          computed_repository_key
        keyserver    new_resource.repository_keyserver unless new_resource.repository_keyserver.nil?
      end

      dpkg_autostart 'jenkins' do
        allow false
      end
    when 'rhel', 'amazon'
      # Needed for installing daemonize package
      yum_epel 'default'

      yum_repository computed_repository_name do
        baseurl computed_repository
        gpgkey  computed_repository_key
      end
    end

    package jenkins_font_packages

    package 'jenkins' do
      version new_resource.version
      options new_resource.package_options if new_resource.package_options
    end

    create_directories

    # Create systemd override directory and configuration
    # Jenkins 2.332.1+ uses systemd and reads configuration from override.conf
    # See https://www.jenkins.io/doc/book/system-administration/systemd-services/
    directory '/etc/systemd/system/jenkins.service.d' do
      owner 'root'
      group 'root'
      mode '0755'
      action :create
    end

    template '/etc/systemd/system/jenkins.service.d/override.conf' do
      source   'jenkins-systemd-override.conf.erb'
      cookbook 'jenkins'
      owner    'root'
      group    'root'
      mode     '0644'
      variables(
        service_options: service_options,
        java: new_resource.java,
        user: new_resource.user,
        group: new_resource.group,
        home: new_resource.home,
        listen_address: new_resource.listen_address,
        port: new_resource.port,
        jvm_options: new_resource.jvm_options,
        jenkins_args: new_resource.jenkins_args,
        extra_variables: new_resource.extra_variables
      )
      notifies :run, 'execute[systemctl daemon-reload]', :immediately
      notifies :restart, 'service[jenkins]', :immediately
    end

    execute 'systemctl daemon-reload' do
      command 'systemctl daemon-reload'
      action :nothing
    end
    create_init_groovy_directory

    service 'jenkins' do
      supports status: true, restart: true, reload: true
      action [:enable, :start]
    end
  end

  def install_war
    # Create the Jenkins user
    user new_resource.user do
      home new_resource.home
      system new_resource.use_system_accounts
      only_if { new_resource.manage_accounts }
    end

    # Create the Jenkins group
    group new_resource.group do
      members new_resource.user
      system new_resource.use_system_accounts
      only_if { new_resource.manage_accounts }
    end

    create_directories

    package jenkins_font_packages

    # Download the remote WAR file
    remote_file ::File.join(new_resource.home, 'jenkins.war') do
      source computed_source
      mode new_resource.war_mode if new_resource.war_mode
      retries new_resource.download_retries if new_resource.download_retries
      retry_delay new_resource.download_retry_delay if new_resource.download_retry_delay
      checksum new_resource.checksum if new_resource.checksum
      owner    new_resource.user
      group    new_resource.group
      notifies :restart, 'service[jenkins]'
    end

    # Disable old runit services (clean up legacy init scripts)
    %w(
      /etc/init.d/jenkins
      /etc/service/jenkins
    ).each do |f|
      file f do
        action :delete
      end
    end

    create_init_groovy_directory

    systemd_unit 'jenkins.service' do
      content <<~EOU
        #
        # Generated by Chef for #{node['fqdn']}
        # Changes will be overwritten!
        #

        [Unit]
        Description=Jenkins master service (WAR)

        [Service]
        Type=simple
        User=#{new_resource.user}
        Group=#{new_resource.group}
        Environment="HOME=#{new_resource.home}"
        Environment="JENKINS_HOME=#{new_resource.home}"
        WorkingDirectory=#{new_resource.home}
        #{war_environment}
        #{service_options}
        ExecStart=/bin/sh -c 'exec #{"#{new_resource.java} #{new_resource.jvm_options} -jar jenkins.war --httpPort=#{new_resource.port} --httpListenAddress=#{new_resource.listen_address} #{new_resource.jenkins_args}".gsub("'", "\\\\'")}'

        [Install]
        WantedBy=multi-user.target
      EOU
      action :create
      notifies :restart, 'service[jenkins]'
    end

    service 'jenkins' do
      action [:enable, :start]
    end
  end

  def create_directories
    directory new_resource.home do
      owner     new_resource.user
      group     new_resource.group
      mode      new_resource.mode
      recursive true
    end

    directory new_resource.log_directory do
      owner new_resource.user
      group new_resource.group
      mode      new_resource.log_mode
      recursive true
    end

    # Create/fix permissions on supplemental directories (package install only)
    if new_resource.install_method == 'package'
      %w(cache lib run).each do |folder|
        directory "fix permissions for /var/#{folder}/jenkins" do
          path "/var/#{folder}/jenkins"
          owner new_resource.user
          group new_resource.group
          mode new_resource.mode
          action :create
        end
      end
    end
  end

  def create_init_groovy_directory
    directory "#{new_resource.home}/init.groovy.d" do
      owner new_resource.user
      group new_resource.group
      mode '0755'
      action :create
    end
  end

  def persist_runtime_configuration
    node.run_state[:jenkins_runtime_config] ||= {}
    node.run_state[:jenkins_runtime_config].merge!(
      endpoint: new_resource.endpoint,
      home: new_resource.home,
      java: new_resource.java,
      update_center_mirror: new_resource.update_center_mirror,
      update_center_channel: new_resource.update_center_channel,
      update_center_sleep: new_resource.update_center_sleep,
      user: new_resource.user,
      group: new_resource.group
    )
  end

  def computed_source
    return new_resource.source if new_resource.source

    channel_path = case new_resource.channel
                   when 'stable'
                     'war-stable'
                   when 'current', 'latest'
                     'war'
                   end
    "#{new_resource.mirror.chomp('/')}/#{channel_path}/#{new_resource.version || 'latest'}/jenkins.war"
  end

  def package_channel
    new_resource.channel == 'latest' ? 'current' : new_resource.channel
  end

  def computed_repository_name
    return new_resource.repository_name if new_resource.repository_name

    case [node['platform_family'], package_channel]
    when %w(debian stable), %w(rhel stable), %w(amazon stable)
      'jenkins-ci-stable'
    when %w(debian current), %w(rhel current), %w(amazon current)
      'jenkins-ci-current'
    end
  end

  def computed_repository
    return new_resource.repository if new_resource.repository

    case [node['platform_family'], package_channel]
    when %w(debian stable)
      'https://pkg.jenkins.io/debian-stable'
    when %w(rhel stable), %w(amazon stable)
      'https://pkg.jenkins.io/rpm-stable'
    when %w(debian current)
      'https://pkg.jenkins.io/debian'
    when %w(rhel current), %w(amazon current)
      'https://pkg.jenkins.io/rpm'
    end
  end

  def computed_repository_key
    return new_resource.repository_key if new_resource.repository_key

    case [node['platform_family'], package_channel]
    when %w(debian stable)
      'https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key'
    when %w(rhel stable), %w(amazon stable)
      'https://pkg.jenkins.io/rpm-stable/jenkins.io-2026.key'
    when %w(debian current)
      'https://pkg.jenkins.io/debian/jenkins.io-2026.key'
    when %w(rhel current), %w(amazon current)
      'https://pkg.jenkins.io/rpm/jenkins.io-2026.key'
    end
  end

  def jenkins_font_packages
    case node['platform_family']
    when 'debian'
      %w(fontconfig)
    when 'rhel', 'amazon', 'fedora'
      %w(fontconfig dejavu-sans-fonts)
    when 'suse'
      %w(fontconfig dejavu-fonts)
    else
      []
    end
  end

  def service_options
    limits = (new_resource.ulimits || {}).transform_keys(&:to_s)
    limits['n'] ||= new_resource.maxopenfiles if new_resource.property_is_set?(:maxopenfiles)
    settings = {
      Restart: new_resource.restart_policy,
      RestartSec: new_resource.restart_delay,
      TimeoutStartSec: new_resource.start_timeout,
      TimeoutStopSec: new_resource.stop_timeout,
    }.compact
    [ulimits_to_systemd(limits), *settings.map { |key, value| "#{key}=#{value}" }].reject(&:empty?).join("\n")
  end

  def war_environment
    new_resource.extra_variables.map do |key, value|
      raise ArgumentError, 'Invalid environment key' unless key.to_s.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/)
      raise ArgumentError, 'Environment values must be single-line' if value.to_s.match?(/[\r\n]/)
      "Environment=#{"#{key}=#{value}".gsub('%', '%%').dump}"
    end.join("\n")
  end

  def ulimits_to_systemd(ulimits)
    return '' unless ulimits

    ulimits.map do |key, value|
      case key
      when 'c'
        "LimitCORE=#{value}"
      when 'd'
        "LimitDATA=#{value}"
      when 'f'
        "LimitFSIZE=#{value}"
      when 'l'
        "LimitMEMLOCK=#{value}"
      when 'n'
        "LimitNOFILE=#{value}"
      when 's'
        "LimitSTACK=#{value}"
      when 't'
        "LimitCPU=#{value}"
      when 'u'
        "LimitNPROC=#{value}"
      when 'v'
        "LimitAS=#{value}"
      end
    end.compact.join("\n")
  end
end
