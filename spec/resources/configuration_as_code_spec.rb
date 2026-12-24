require 'spec_helper'

describe 'jenkins_configuration_as_code' do
  platform 'ubuntu', '22.04'
  step_into :jenkins_configuration_as_code, :jenkins_executor_config

  let(:client) { instance_double(Jenkins::Executor) }

  before do
    allow_any_instance_of(Jenkins::Helper).to receive(:authenticated_executor).and_return(client)
  end

  context 'when staging a configuration' do
    recipe do
      jenkins_executor_config 'ci' do
        home '/srv/ci'
        user 'ci'
        group 'build'
      end

      jenkins_configuration_as_code 'ci' do
        content "jenkins:\n  systemMessage: Hello\n"
      end
    end

    it 'writes a private file without reloading' do
      expect(client).not_to receive(:groovy!)
      is_expected.to create_file('/srv/ci/jenkins.yaml').with(owner: 'ci', group: 'build', mode: '0600', sensitive: true, backup: false)
    end
  end

  context 'with a malformed configuration' do
    recipe do
      jenkins_configuration_as_code 'ci' do
        content 'jenkins: [bad'
        reload_on_change true
      end
    end

    it 'fails before a reload' do
      expect(client).not_to receive(:groovy!)
      expect { chef_run }.to raise_error(ArgumentError, /Invalid Jenkins configuration YAML/)
    end
  end

  context 'when reloading explicitly' do
    recipe do
      jenkins_configuration_as_code 'ci' do
        action :reload
      end
    end

    it 'uses the plugin on the authenticated controller' do
      expect(client).to receive(:groovy!).with('io.jenkins.plugins.casc.ConfigurationAsCode.get().configure()')
      expect(chef_run.jenkins_configuration_as_code('ci')).to be_updated_by_last_action
    end
  end

  context 'when removing the managed file' do
    recipe do
      jenkins_configuration_as_code 'ci' do
        action :delete
      end
    end

    it { is_expected.to delete_file('/var/lib/jenkins/jenkins.yaml').with(backup: false, sensitive: true) }
  end
end
