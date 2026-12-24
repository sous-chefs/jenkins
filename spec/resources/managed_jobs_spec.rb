require 'spec_helper'
require 'base64'

describe 'Jenkins managed job resources' do
  platform 'ubuntu', '24.04'
  step_into :jenkins_folder, :jenkins_pipeline, :jenkins_multibranch_pipeline
  let(:executor) { instance_double(Jenkins::Executor) }
  let(:scripts) { [] }
  let(:state) { 'create' }

  before do
    allow_any_instance_of(Jenkins::Helper).to receive(:executor).and_return(executor)
    allow(executor).to receive(:groovy!) do |script|
      scripts << script
      state
    end
  end

  def payload(script)
    JSON.parse(Base64.strict_decode64(script[/new String\('([^']+)'/, 1]))
  end

  context 'nested projects' do
    recipe do
      jenkins_folder 'services' do
        description 'Builds $HOME'
      end
      jenkins_pipeline 'services/frontend' do
        repository 'https://example.org/web.git'
        credentials_id 'scm-team'
        branch '*/stable'
        script_path 'ci/Jenkinsfile'
      end
      jenkins_multibranch_pipeline 'services/api' do
        repository 'git@example.org:team/api.git'
      end
    end

    it 'plans before applying, keeping user data out of Groovy source' do
      chef_run
      expect(scripts.size).to eq 6
      expect(scripts.map { |s| payload(s)['apply'] }).to eq [false, true] * 3
      expect(scripts.first).not_to include('Builds $HOME')
      expect(payload(scripts.first)['description']).to eq 'Builds $HOME'
      expect(payload(scripts[3])).to include('name' => 'services/frontend', 'credentials_id' => 'scm-team', 'branch' => '*/stable', 'script_path' => 'ci/Jenkinsfile')
      expect(payload(scripts.last)).to include('script_path' => 'Jenkinsfile', 'disabled' => true)
    end

    context 'when settings match' do
      let(:state) { 'unchanged' }

      it 'only reads the controller' do
        chef_run
        expect(scripts.map { |s| payload(s)['apply'] }).to eq [false] * 3
      end
    end

    context 'when the controller returns unexpected output' do
      let(:state) { 'not ready' }

      it 'fails before writing' do
        expect { chef_run }.to raise_error(RuntimeError, /Unexpected Jenkins item response/)
        expect(scripts.size).to eq 1
      end
    end
  end

  context 'when a pipeline lacks a repository' do
    recipe { jenkins_pipeline 'frontend' }

    it 'fails before calling Jenkins' do
      expect { chef_run }.to raise_error(ArgumentError, /Git repository/)
      expect(scripts).to be_empty
    end
  end

  ['../Jenkinsfile', 'sub/../file', '/etc/file', 'C:/etc/file', 'sub\file'].each do |path|
    context "with invalid path #{path}" do
      recipe do
        jenkins_pipeline 'frontend' do
          repository 'https://example.org/web.git'
          script_path path
        end
      end

      it 'rejects non-relative paths' do
        expect { chef_run }.to raise_error(Chef::Exceptions::ValidationFailed)
        expect(scripts).to be_empty
      end
    end
  end

  context 'deletion' do
    let(:state) { 'unchanged' }
    recipe do
      jenkins_folder('empty') { action :delete }
      jenkins_pipeline('old') { action :delete }
      jenkins_multibranch_pipeline('retired') { action :delete }
    end

    it 'accepts a missing target without requiring SCM properties' do
      chef_run
      expect(scripts.map { |s| payload(s)['remove'] }).to eq [true] * 3
    end
  end
end
