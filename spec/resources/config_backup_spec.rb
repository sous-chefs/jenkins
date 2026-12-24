require 'spec_helper'

describe 'jenkins_config_backup' do
  platform 'ubuntu', '22.04'
  step_into :jenkins_config_backup, :jenkins_executor_config

  context 'when backing up' do
    recipe do
      jenkins_config_backup '/root/jenkins.xml'
    end

    it 'writes a private root-owned snapshot' do
      expect(Jenkins::ControllerConfig).to receive(:read).with('/var/lib/jenkins/config.xml', '/root/jenkins.xml').and_return('xml')
      is_expected.to create_file('/root/jenkins.xml').with(owner: 'root', group: 'root', mode: '0600', content: 'xml', sensitive: true, backup: false)
    end
  end

  context 'when restoring' do
    recipe do
      jenkins_executor_config 'ci' do
        home '/srv/ci'
        user 'ci'
        group 'build'
      end

      jenkins_config_backup '/root/jenkins.xml' do
        action :restore
      end
    end

    it 'restores to the configured home and account' do
      expect(Jenkins::ControllerConfig).to receive(:read).with('/root/jenkins.xml', '/srv/ci/config.xml').and_return('xml')
      is_expected.to create_file('/srv/ci/config.xml').with(owner: 'ci', group: 'build', mode: '0600', content: 'xml', atomic_update: true)
    end
  end
end
