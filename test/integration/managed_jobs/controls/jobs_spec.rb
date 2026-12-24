folder = '/var/lib/jenkins/jobs/services'
describe file("#{folder}/config.xml") do
  its('content') { should include('<description>Managed builds</description>') }
end

describe file("#{folder}/jobs/frontend/config.xml") do
  its('content') { should include('<url>https://example.org/project.git</url>') }
  its('content') { should include('<name>*/stable</name>') }
  its('content') { should include('<scriptPath>ci/Jenkinsfile</scriptPath>') }
  its('content') { should include('<disabled>true</disabled>') }
  its('content') { should include('<lightweight>true</lightweight>') }
end

describe file("#{folder}/jobs/api/config.xml") do
  its('content') { should include('<remote>https://example.org/api.git</remote>') }
  its('content') { should include('BranchDiscoveryTrait') }
  its('content') { should include('<disabled>true</disabled>') }
end

describe file('/var/lib/jenkins/jobs/retired') do
  it { should_not exist }
end
