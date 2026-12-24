require 'rexml/document'

module Jenkins
  module ControllerConfig
    def self.read(source, destination)
      if ::File.expand_path(source) == ::File.expand_path(destination) || ::File.identical?(source, destination)
        raise ArgumentError, 'Controller configuration and backup must be different files'
      end

      if ::File.symlink?(destination) || (::File.exist?(destination) && !::File.file?(destination))
        raise ArgumentError, 'Expected a regular destination file'
      end

      raise ArgumentError, 'Expected a regular controller configuration file' unless ::File.file?(source) && !::File.symlink?(source)

      content = ::File.open(source, ::File::RDONLY | ::File::NOFOLLOW, &:read)
      validate!(content)
      content
    end

    def self.validate!(content)
      raise ArgumentError, 'Unsupported XML document type' if content.include?('<!DOCTYPE')

      root = REXML::Document.new(content).root
      raise ArgumentError, 'Invalid Jenkins config.xml' unless root && %w(hudson jenkins).include?(root.name)

      security = root.get_elements('useSecurity')
      raise ArgumentError, 'Jenkins security must be enabled' unless security.size == 1 && security.first.text == 'true'

      %w(securityRealm authorizationStrategy).each do |key|
        entries = root.get_elements(key)
        klass = entries.first&.attributes&.[]('class').to_s
        unless entries.size == 1 && !klass.empty? && !klass.match?(/Unsecured|SecurityRealm\$(?:None|1)\z/i)
          raise ArgumentError, "Expected a secured Jenkins #{key}"
        end
      end
    rescue REXML::ParseException
      raise ArgumentError, 'Invalid Jenkins config.xml', cause: nil
    end
  end
end
