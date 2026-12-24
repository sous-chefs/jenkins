# frozen_string_literal: true

describe file('/etc/systemd/system/jenkins-agent-ci-worker.service') do
  its('content') { should include('User=jenkins') }
  its('content') { should include('-url http://localhost:8080 -name ci-worker -secret @/etc/jenkins/agent-secret -workDir /var/lib/jenkins-agent/ci-worker -webSocket') }
end

describe file('/var/lib/jenkins-agent/ci-worker') do
  it { should be_directory }
  its('owner') { should eq 'jenkins' }
  its('mode') { should cmp '0750' }
end

describe file('/var/lib/jenkins/nodes/ci-worker/config.xml') do
  its('content') { should include('hudson.slaves.JNLPLauncher') }
  its('content') { should include('<label>builders linux preserved</label>') }
  its('content') { should include('<string>KEEP</string>', '<string>yes</string>') }
  its('content') { should include('<string>JAVA_HOME</string>', '<string>/usr/lib/jvm/default-java</string>') }
end

describe file('/var/lib/jenkins/nodes/ci-archive/config.xml') do
  its('content') { should include('<label>maintenance prsrv_pinned</label>') }
  its('content') { should_not include('EnvironmentVariablesNodeProperty') }
end
