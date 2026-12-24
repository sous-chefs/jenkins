# frozen_string_literal: true

require 'spec_helper'

describe 'Jenkins node settings' do
  platform 'ubuntu', '22.04'
  step_into :jenkins_node_settings

  let(:cli) { instance_double(Jenkins::Executor) }

  before do
    allow_any_instance_of(Jenkins::Helper).to receive(:executor).and_return(cli)
  end

  context 'adding labels and environment variables' do
    recipe do
      jenkins_node_settings 'ci-worker' do
        labels %w(linux arm64)
        environment 'PATH+JAVA' => '/opt/my java/bin', 'MESSAGE' => "worker's $USER"
      end
    end

    it 'transports structured input and only writes when a change is needed' do
      scripts = []
      allow(cli).to receive(:groovy!) do |script|
        scripts << script
        'changed'
      end
      chef_run
      expect(scripts.size).to eq(2)
      expect(scripts.first).to include('def apply = false')
      expect(scripts.last).to include('def apply = true')
      expect(scripts.last).not_to include("worker's $USER")
      data = JSON.parse(Base64.strict_decode64(scripts.last[/'.*?'\.decodeBase64/, 0].split("'")[1]))
      expect(data).to include('name' => 'ci-worker', 'labels' => %w(linux arm64), 'purge' => false)
      expect(data['environment']['MESSAGE']).to eq("worker's $USER")
    end

    it 'skips updates for converged settings' do
      expect(cli).to receive(:groovy!).once.and_return('unchanged')
      chef_run
    end

    it 'fails when the CLI returns unexpected output' do
      allow(cli).to receive(:groovy!).and_return('missing')
      expect { chef_run }.to raise_error(/Unexpected Jenkins node settings response/)
    end
  end

  context 'purging labels only' do
    recipe do
      jenkins_node_settings 'ci-worker' do
        labels []
        purge true
      end
    end

    it 'distinguishes an omitted environment from an empty one' do
      expect(cli).to receive(:groovy!) do |script|
        payload = script[/'.*?'\.decodeBase64/, 0].split("'")[1]
        expect(JSON.parse(Base64.strict_decode64(payload))).to include('labels' => [], 'environment' => nil, 'purge' => true)
        'unchanged'
      end
      chef_run
    end
  end
end
