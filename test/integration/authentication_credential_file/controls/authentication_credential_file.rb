# copyright: 2026, Sous Chefs

title 'Jenkins Authentication Credential File'

control 'jenkins_authentication_credential_file-1.0' do
  impact 0.7
  title 'Credential-file authentication manages secured Jenkins resources'

  describe file('/var/lib/jenkins/.cli-credentials') do
    it { should exist }
    its('mode') { should cmp '0600' }
  end

  describe jenkins_plugin('greenballs') do
    it { should exist }
  end

  describe jenkins_user('random-bob') do
    it { should exist }
  end

  describe jenkins_job('secure-smoke') do
    it { should exist }
    its('command') { should eq 'echo secure credential file' }
  end

  describe file('/var/lib/jenkins/chef-script-marker.txt') do
    it { should exist }
    its('content') { should eq 'credential-file' }
  end
end

control 'jenkins-plugin-lock' do
  impact 0.7
  title 'The plugin lock records the exact archive installed by the authenticated CLI'

  describe json('/var/lib/jenkins/plugins.lock.json') do
    its(%w(greenballs version)) { should_not be_empty }
    its(%w(greenballs sha256)) { should match(/\A[0-9a-f]{64}\z/) }
  end
end

control 'jenkins-offline-plugin' do
  title 'Offline installation copies the locked archive into an empty home'
  lock = json('/var/lib/jenkins/plugins.lock.json')
  describe file('/var/lib/jenkins/offline/plugins/greenballs.jpi') do
    its('sha256sum') { should eq lock['greenballs']['sha256'] }
    its('owner') { should eq 'jenkins' }
    its('group') { should eq 'jenkins' }
  end
end
