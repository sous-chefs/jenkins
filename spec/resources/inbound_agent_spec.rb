# frozen_string_literal: true

require 'spec_helper'

describe 'Jenkins inbound agent' do
  platform 'ubuntu', '22.04'
  step_into :jenkins_inbound_agent

  context 'with the current Remoting arguments' do
    recipe do
      jenkins_inbound_agent 'builder-1' do
        controller_url 'https://ci.example.org/jenkins/'
        secret_file '/etc/jenkins/secrets/builder'
      end
    end

    it 'keeps the secret in a separately managed file' do
      unit = chef_run.systemd_unit('jenkins-agent-builder-1.service')
      expect(unit.content).to include('User=jenkins', 'WorkingDirectory=/var/lib/jenkins-agent/builder-1')
      expect(unit.content).to include('ExecStart=/usr/bin/java -jar /opt/jenkins/agent.jar -url https://ci.example.org/jenkins/ -name builder-1 -secret @/etc/jenkins/secrets/builder -workDir /var/lib/jenkins-agent/builder-1')
      expect(unit.content).not_to include('-jnlpUrl', '-webSocket')
    end

    it { is_expected.to create_directory('/var/lib/jenkins-agent/builder-1').with(owner: 'jenkins', group: 'jenkins', mode: '0750') }
  end

  context 'using WebSocket transport' do
    recipe do
      jenkins_inbound_agent 'builder-2' do
        controller_url 'https://ci.example.org'
        secret_file '/etc/jenkins/secrets/builder-2'
        java_path '/opt/java/bin/java'
        agent_jar '/srv/jenkins/agent.jar'
        user 'worker'
        group 'build'
        work_dir '/srv/agent'
        web_socket true
      end
    end

    it 'uses custom paths and one WebSocket endpoint' do
      unit = chef_run.systemd_unit('jenkins-agent-builder-2.service')
      expect(unit.content).to include('User=worker', 'Group=build', 'ExecStart=/opt/java/bin/java -jar /srv/jenkins/agent.jar')
      expect(unit.content).to include('-url https://ci.example.org -name builder-2 -secret @/etc/jenkins/secrets/builder-2 -workDir /srv/agent -webSocket')
    end
  end

  context 'when managing service state' do
    recipe do
      jenkins_inbound_agent 'builder-2' do
        action [:enable, :start]
      end
    end

    it { is_expected.to enable_systemd_unit('jenkins-agent-builder-2.service') }
    it { is_expected.to start_systemd_unit('jenkins-agent-builder-2.service') }
  end

  context 'deleting a service' do
    before do
      allow(File).to receive(:exist?).and_call_original
      allow(File).to receive(:exist?).with('/etc/systemd/system/jenkins-agent-builder.service').and_return(true)
    end

    recipe do
      jenkins_inbound_agent 'builder' do
        action :delete
      end
    end

    it { is_expected.to delete_systemd_unit('jenkins-agent-builder.service') }
    it { is_expected.not_to delete_directory('/var/lib/jenkins-agent/builder') }
  end

  ['https://user@example.com', 'https://ci.example.com -extra', 'https://ci.example.com/%i', 'http://example.com'].each do |url|
    context "with an invalid controller URL #{url}" do
      recipe do
        jenkins_inbound_agent 'invalid' do
          controller_url url
          secret_file '/etc/jenkins/secret'
        end
      end

      it 'rejects the value before creating a unit' do
        expect { chef_run }.to raise_error(Chef::Exceptions::ValidationFailed, /controller_url/)
      end
    end
  end
end
