# frozen_string_literal: true

require 'spec_helper'

describe 'jenkins_plugin_set' do
  platform 'ubuntu', '24.04'
  step_into :jenkins_plugin_set

  context 'explicit plugin versions' do
    recipe do
      jenkins_plugin_set 'controller' do
        plugins 'git' => '5.4.1', 'workflow-aggregator' => :latest
      end
    end

    it 'uses the normal plugin resource for each entry' do
      is_expected.to install_jenkins_plugin('git').with(version: '5.4.1')
      is_expected.to install_jenkins_plugin('workflow-aggregator').with(version: :latest)
    end
  end

  context 'from plugins.txt' do
    before do
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with('/etc/plugins.txt')
                                   .and_return("# controller\n\ngit:5.4.1\ngreenballs\nconfiguration-as-code:1903.v0041a_2b\n")
    end

    recipe do
      jenkins_plugin_set 'controller' do
        manifest '/etc/plugins.txt'
      end
    end

    it 'supports comments, bare names and modern incremental versions' do
      is_expected.to install_jenkins_plugin('git').with(version: '5.4.1')
      is_expected.to install_jenkins_plugin('greenballs').with(version: :latest)
      is_expected.to install_jenkins_plugin('configuration-as-code').with(version: '1903.v0041a_2b')
    end
  end

  context 'a conflicting declaration' do
    recipe do
      jenkins_plugin_set 'controller' do
        plugins 'git' => :latest
        manifest '/etc/plugins.txt'
      end
    end

    it { expect { chef_run }.to raise_error(ArgumentError, /exactly one/) }
  end

  context 'invalid manifest' do
    before do
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with('/etc/plugins.txt').and_return(contents)
    end

    recipe do
      jenkins_plugin_set 'controller' do
        manifest '/etc/plugins.txt'
      end
    end

    ["git:1\ngit:2", 'git:', 'git:2:http://other', '../example', '-deploy', "git:\t9", '# comment'].each do |value|
      context value.inspect do
        let(:contents) { value }

        it { expect { chef_run }.to raise_error(ArgumentError) }
      end
    end
  end

  context 'record and verify installed plugins' do
    let(:lock) { { 'git' => { 'version' => '5.4.1', 'sha256' => 'a' * 64 } } }
    let(:archives) { instance_double(Jenkins::PluginLock, snapshot: lock, verify: {}) }

    before do
      allow(Jenkins::PluginLock).to receive(:new).with('/var/lib/jenkins/plugins', '2.580.3').and_return(archives)
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with('/etc/plugins.lock').and_return(JSON.generate(lock))
    end

    recipe do
      jenkins_plugin_set 'controller' do
        lockfile '/etc/plugins.lock'
        core_version '2.580.3'
        action %i(lock validate)
      end
    end

    it 'writes stable JSON and checks the saved lock' do
      is_expected.to create_file('/etc/plugins.lock').with(content: JSON.pretty_generate(lock) + "\n", mode: '0644')
      expect(archives).to have_received(:verify).with(lock)
    end
  end

  context 'offline controller' do
    let(:lock) { { 'git' => { 'version' => '5.4.1', 'sha256' => 'a' * 64 } } }
    let(:archives) { instance_double(Jenkins::PluginLock) }

    before do
      allow(Jenkins::PluginLock).to receive(:new).with('/srv/plugin files', '2.580.3').and_return(archives)
      allow(archives).to receive(:verify).with(lock).and_return('git' => '/srv/plugin files/git.hpi')
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with('/etc/plugins.lock').and_return(JSON.generate(lock))
    end

    recipe do
      jenkins_plugin_set 'controller' do
        offline_dir '/srv/plugin files'
        lockfile '/etc/plugins.lock'
        core_version '2.580.3'
      end
    end

    it 'installs a checksummed local archive without the online plugin resource' do
      is_expected.to create_remote_file('/var/lib/jenkins/plugins/git.jpi').with(
        source: ['file:///srv/plugin%20files/git.hpi'], checksum: 'a' * 64, owner: 'jenkins', group: 'jenkins', atomic_update: true
      )
      is_expected.not_to install_jenkins_plugin('git')
    end

    it 'stops when validation fails' do
      allow(archives).to receive(:verify).and_raise(ArgumentError, 'Invalid checksum')
      expect { chef_run }.to raise_error(ArgumentError, /Invalid checksum/)
    end

    it 'reuses a legacy destination' do
      allow(File).to receive(:exist?).and_call_original
      allow(File).to receive(:exist?).with('/var/lib/jenkins/plugins/git.hpi').and_return(true)
      is_expected.to create_remote_file('/var/lib/jenkins/plugins/git.hpi')
    end
  end

  context 'offline directory without a lock' do
    recipe do
      jenkins_plugin_set 'controller' do
        offline_dir '/srv/plugins'
      end
    end

    it { expect { chef_run }.to raise_error(ArgumentError, /Offline installation requires/) }
  end
end
