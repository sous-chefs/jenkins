require 'net/http'
require 'timeout'

module Jenkins
  class ControllerReadiness
    class DeadlineExceeded < StandardError; end

    def initialize(endpoint, timeout, interval)
      @uri = URI("#{endpoint.chomp('/')}/login")
      @timeout = timeout
      @interval = interval
    end

    def wait(previous_session: nil)
      Timeout.timeout(@timeout, DeadlineExceeded, "Jenkins did not become ready within #{@timeout} seconds") do
        loop do
          current = session
          return current if current && current != previous_session

          sleep @interval
        end
      end
    end

    private

    def session
      response = Net::HTTP.get_response(@uri)
      return unless %w(200 403).include?(response.code)

      value = response['X-Jenkins-Session']
      value unless value.to_s.empty?
    rescue SocketError, SystemCallError, EOFError, Timeout::Error
      nil
    end
  end
end
