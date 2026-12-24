# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'zip'

describe Jenkins::PluginLock do
  around do |example|
    Dir.mktmpdir do |dir|
      @dir = dir
      example.run
    end
  end

  def archive(id, version, dependencies = nil, extension: 'jpi', short_name: id)
    path = File.join(@dir, "#{id}.#{extension}")
    Zip::OutputStream.open(path) do |zip|
      zip.put_next_entry 'META-INF/MANIFEST.MF'
      zip.write "Manifest-Version: 1.0\r\nShort-Name: #{short_name}\r\nPlugin-Version: #{version}\r\nJenkins-Version: 2.500.1\r\n"
      zip.write "Plugin-Dependencies: #{dependencies}\r\n" if dependencies
      zip.write "\r\nName: ignored\r\nPlugin-Version: 0.0\r\n"
    end
    path
  end

  let(:set) { described_class.new(@dir, '2.501') }

  it 'locks both archive types and resolves folded dependencies while excluding optional ones' do
    plugin = archive('git', '5.4.1', "scm:123.v0000,\r\n optional:2;resolution:=optional")
    archive('scm', '130.v11_b2', extension: 'hpi')
    lock = set.snapshot
    expect(lock.keys).to eq %w(git scm)
    expect(lock['git']).to eq('version' => '5.4.1', 'sha256' => Digest::SHA256.file(plugin).hexdigest)
    expect(set.verify(lock)).to eq('git' => plugin, 'scm' => File.join(@dir, 'scm.hpi'))
  end

  it 'requires a dependency to be in the lock, even when an extra archive is present' do
    archive('git', '5.4.1', 'scm:1.5')
    archive('scm', '1.6')
    expect { set.verify(set.snapshot.reject { |name, _| name == 'scm' }) }.to raise_error(ArgumentError, /git requires scm/)
  end

  it 'compares dependency versions numerically' do
    archive('git', '5.4.1', 'scm:1.10')
    archive('scm', '1.9')
    expect { set.snapshot }.to raise_error(ArgumentError, /git requires scm.*1.10/)
  end

  it 'checks installed optional dependencies' do
    archive('git', '5.4.1', 'scm:2;resolution:=optional')
    archive('scm', '1')
    expect { set.snapshot }.to raise_error(ArgumentError, /git requires scm/)
  end

  it 'requires a compatible controller' do
    archive('git', '5.4.1')
    expect { described_class.new(@dir, '2.500').snapshot }.to raise_error(ArgumentError, /git requires Jenkins >= 2.500.1/)
  end

  it 'rejects an archive bearing another plugin ID' do
    archive('git', '5.4.1', short_name: 'scm')
    expect { set.snapshot }.to raise_error(ArgumentError, /Short-Name/)
  end

  it 'checks each SHA-256 before parsing the archive' do
    path = archive('git', '5.4.1')
    lock = set.snapshot
    File.write(path, 'not an archive')
    expect { set.verify(lock) }.to raise_error(ArgumentError, /checksum.*git/)
  end

  it 'rejects drift from the locked plugin version' do
    archive('git', '5.4.1')
    lock = set.snapshot
    lock['git']['version'] = '5.4.0'
    expect { set.verify(lock) }.to raise_error(ArgumentError, /version.*git/)
  end

  it 'prevents path traversal through the lock' do
    expect { set.verify('../bad' => {}) }.to raise_error(ArgumentError, /plugin ID/)
  end

  it 'does not accept ambiguous or missing archives' do
    archive('git', '5.4.1')
    archive('git', '5.4.1', extension: 'hpi')
    expect { set.snapshot }.to raise_error(ArgumentError, /one archive/)
  end
end
