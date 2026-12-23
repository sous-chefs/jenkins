require 'spec_helper'

describe 'Jenkins controller settings' do
  platform 'ubuntu', '22.04'
  step_into :jenkins_install

  context 'with a managed package' do
    recipe do
      jenkins_install 'ci' do
        channel 'latest'
        java '/opt/java/bin/java'
        package_options '--no-install-recommends'
        maxopenfiles 16000
        ulimits u: 4000
        restart_policy 'on-failure'
        restart_delay 0
        start_timeout 300
        stop_timeout 45
        log_mode '0750'
      end
    end
    it { is_expected.to add_apt_repository('jenkins-ci-current').with(uri: 'https://pkg.jenkins.io/debian') }
    it { is_expected.to install_package('jenkins').with(options: ['--no-install-recommends']) }
    it { is_expected.to create_directory('/var/log/jenkins').with(mode: '0750') }
    it 'applies Java selection and service policy' do
      %w(JENKINS_JAVA_CMD=/opt/java/bin/java LimitNOFILE=16000 LimitNPROC=4000 Restart=on-failure RestartSec=0 TimeoutStartSec=300 TimeoutStopSec=45).each do |setting|
        is_expected.to render_file('/etc/systemd/system/jenkins.service.d/override.conf').with_content(setting)
      end
    end
  end

  context 'with WAR installation' do
    recipe do
      jenkins_install 'ci' do
        java '/usr/bin/java'
        install_method 'war'
        mirror 'https://jenkins.example.org/cache/'
        version '2.580.3'
        manage_accounts false
        extra_variables 'CI_TEAM' => 'tools'
        war_mode '0640'
        download_retries 3
        download_retry_delay 10
        maxopenfiles 9000
        ulimits n: 12000
        start_timeout 300
      end
    end
    it { is_expected.not_to create_user('jenkins') }
    it { is_expected.not_to create_group('jenkins') }
    it 'uses the selected source, mode and transfer policy' do
      is_expected.to create_remote_file('/var/lib/jenkins/jenkins.war').with(
        source: ['https://jenkins.example.org/cache/war-stable/2.580.3/jenkins.war'], mode: '0640', retries: 3, retry_delay: 10
      )
    end
    it 'applies the explicit limits and restarts after configuration changes' do
      unit = chef_run.systemd_unit('jenkins.service')
      expect(unit.content).to include('Environment="CI_TEAM=tools"', 'TimeoutStartSec=300', 'LimitNOFILE=12000')
      expect(unit.content).not_to include('LimitNOFILE=9000')
      expect(unit).to notify('service[jenkins]').to(:restart).delayed
    end
  end
end
