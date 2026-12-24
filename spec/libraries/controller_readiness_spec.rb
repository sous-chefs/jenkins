require 'spec_helper'

describe Jenkins::ControllerReadiness do
  subject(:readiness) { described_class.new('https://example.test/ci/', 1, 2) }

  def response(code, session = nil)
    Struct.new(:code, :headers) do
      def [](name)
        headers[name]
      end
    end.new(code, 'X-Jenkins-Session' => session)
  end

  it 'waits past startup errors and generic proxy responses on the configured context path' do
    allow(Net::HTTP).to receive(:get_response).with(URI('https://example.test/ci/login'))
                                              .and_return(response('503', 'abc'), response('403'), response('200', 'ready'))
    expect(readiness).to receive(:sleep).with(2).twice
    expect(readiness.wait).to eq('ready')
  end

  it 'accepts a secured Jenkins response' do
    allow(Net::HTTP).to receive(:get_response).and_return(response('403', 'ready'))
    expect(readiness.wait).to eq('ready')
  end

  it 'times out even when the server is unreachable' do
    allow(Net::HTTP).to receive(:get_response).and_raise(Errno::ECONNREFUSED)
    expect { readiness.wait }.to raise_error(described_class::DeadlineExceeded)
  end

  it 'waits for the old session to be replaced' do
    allow(Net::HTTP).to receive(:get_response).and_return(response('200', 'old'), response('200', 'new'))
    expect(readiness).to receive(:sleep).with(2).once
    expect(readiness.wait(previous_session: 'old')).to eq('new')
  end
end
