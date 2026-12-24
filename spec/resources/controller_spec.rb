require 'spec_helper'

describe 'jenkins_controller' do
  platform 'ubuntu', '22.04'
  step_into :jenkins_controller, :jenkins_executor_config

  context 'when waiting for a controller' do
    recipe do
      jenkins_executor_config 'ci' do
        endpoint 'http://ci.example.test/controller'
      end

      jenkins_controller 'ci' do
        wait_timeout 30
        poll_interval 3
      end
    end

    it 'uses the configured endpoint and reports no changes' do
      probe = instance_double(Jenkins::ControllerReadiness)
      expect(Jenkins::ControllerReadiness).to receive(:new).with('http://ci.example.test/controller', 30, 3).and_return(probe)
      expect(probe).to receive(:wait).and_return('ready')
      expect(chef_run.jenkins_controller('ci')).not_to be_updated_by_last_action
    end
  end

  context 'when restarting' do
    recipe do
      jenkins_controller 'ci' do
        action :safe_restart
      end
    end

    it 'requires credentials' do
      expect { chef_run }.to raise_error(ArgumentError, /Configure Jenkins CLI credentials/)
    end

    it 'issues one restart and waits for a different session' do
      client = instance_double(Jenkins::Executor)
      allow_any_instance_of(Jenkins::Helper).to receive(:basic_auth_credentials).and_return(%w(user token))
      allow_any_instance_of(Jenkins::Helper).to receive(:executor).and_return(client)
      probe = instance_double(Jenkins::ControllerReadiness)
      allow(Jenkins::ControllerReadiness).to receive(:new).and_return(probe)
      expect(probe).to receive(:wait).with(no_args).ordered.and_return('before')
      expect(client).to receive(:execute!).with('safe-restart').once.ordered
      expect(probe).to receive(:wait).with(previous_session: 'before').ordered.and_return('after')
      expect(chef_run.jenkins_controller('ci')).to be_updated_by_last_action
    end
  end

  { quiet_down: 'quiet-down', resume: 'cancel-quiet-down' }.each do |operation, command|
    context "when applying #{operation}" do
      recipe do
        jenkins_controller 'ci' do
          action operation
        end
      end

      let(:client) { instance_double(Jenkins::Executor) }
      let(:desired) { operation == :quiet_down }

      before do
        allow_any_instance_of(Jenkins::Helper).to receive(:authenticated_executor).and_return(client)
      end

      it 'leaves an already converged controller alone' do
        expect(client).to receive(:groovy!).with(/isQuietingDown/).and_return(desired.to_s)
        expect(client).not_to receive(:execute!)
        expect(chef_run.jenkins_controller('ci')).not_to be_updated_by_last_action
      end

      it 'changes mode only when needed' do
        expect(client).to receive(:groovy!).with(/isQuietingDown/).and_return((!desired).to_s)
        expect(client).to receive(:execute!).with(command)
        expect(chef_run.jenkins_controller('ci')).to be_updated_by_last_action
      end

      it 'fails without changing mode on an unexpected response' do
        expect(client).to receive(:groovy!).and_return('unknown')
        expect(client).not_to receive(:execute!)
        expect { chef_run }.to raise_error(/Unexpected Jenkins quiet mode/)
      end
    end
  end
end
