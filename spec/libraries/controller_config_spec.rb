require 'spec_helper'
require 'tmpdir'

describe Jenkins::ControllerConfig do
  let(:xml) do
    <<~XML
      <?xml version='1.1' encoding='UTF-8'?>
      <hudson>
        <useSecurity>true</useSecurity>
        <securityRealm class="hudson.security.HudsonPrivateSecurityRealm"/>
        <authorizationStrategy class="hudson.security.FullControlOnceLoggedInAuthorizationStrategy"/>
      </hudson>
    XML
  end

  it 'reads the original XML and rejects identical or linked files' do
    Dir.mktmpdir do |dir|
      config = File.join(dir, 'config.xml')
      snapshot = File.join(dir, 'backup')
      File.write(config, xml)
      expect(described_class.read(config, snapshot)).to eq(xml)
      expect { described_class.read(config, config) }.to raise_error(ArgumentError)
      File.symlink(config, snapshot)
      expect { described_class.read(config, snapshot) }.to raise_error(ArgumentError)
      expect { described_class.read(snapshot, File.join(dir, 'other')) }.to raise_error(ArgumentError)
    end
  end

  it 'rejects malformed XML, incorrect roots, document types and disabled security' do
    [
      '<hudson><broken></hudson>',
      '<project/>',
      '<!DOCTYPE hudson><hudson/>',
      xml.sub('true', 'false'),
      xml.sub('FullControlOnceLoggedInAuthorizationStrategy', 'AuthorizationStrategy$Unsecured'),
      xml.sub('HudsonPrivateSecurityRealm', 'SecurityRealm$None'),
      xml.sub('securityRealm', 'unknown'),
    ].each do |invalid|
      expect { described_class.validate!(invalid) }.to raise_error(ArgumentError)
    end
  end
end
