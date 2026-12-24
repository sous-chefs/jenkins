# frozen_string_literal: true

require 'base64'
require 'json'

unified_mode true

provides :jenkins_node_settings

property :node_name, String, name_property: true, regex: /\A\S.*\z/
property :labels, Array, callbacks: {
  'must be individual label names' => lambda do |values|
    values.all? { |value| value.is_a?(String) && value.match?(/\A[a-zA-Z0-9_.:+-]+\z/) }
  end,
}
property :environment, Hash, callbacks: {
  'must map environment variable names to strings' => lambda do |values|
    values.keys.map(&:to_s).map(&:upcase).uniq.size == values.size && values.all? do |key, value|
      key.is_a?(String) && key.match?(/\A[A-Za-z_][A-Za-z0-9_]*(?:\+[A-Za-z0-9_]+)?\z/) && value.is_a?(String) && !value.include?("\0")
    end
  end,
}
property :purge, [true, false], default: false

action :update do
  raise ArgumentError, 'Specify labels or environment' unless new_resource.labels || new_resource.environment

  if settings_changed?(false)
    converge_by("Update Jenkins node settings for #{new_resource.node_name}") do
      settings_changed?(true)
    end
  end
end

action_class do
  include Jenkins::Helper

  def settings_changed?(apply)
    payload = JSON.generate(name: new_resource.node_name, labels: new_resource.labels,
                            environment: new_resource.environment, purge: new_resource.purge)
    result = executor.groovy!(<<~GROOVY)
      import groovy.json.JsonSlurper
      import hudson.slaves.EnvironmentVariablesNodeProperty
      import jenkins.model.Jenkins

      def apply = #{apply}
      def spec = new JsonSlurper().parseText(new String('#{Base64.strict_encode64(payload)}'.decodeBase64(), 'UTF-8'))
      def controller = Jenkins.get()
      def worker = controller.getNode(spec.name)
      if (worker == null) throw new IllegalArgumentException("Jenkins node does not exist")

      def labels = worker.labelString.tokenize().toSet()
      def desiredLabels = new TreeSet(labels)
      if (spec.labels != null) {
          if (spec.purge) desiredLabels.removeAll { !it.startsWith('prsrv_') }
          desiredLabels.addAll(spec.labels)
      }

      def props = worker.nodeProperties
      def current = props.get(EnvironmentVariablesNodeProperty.class)
      def variables = new TreeMap(String.CASE_INSENSITIVE_ORDER)
      if (current != null) variables.putAll(current.envVars)
      def desired = new TreeMap(String.CASE_INSENSITIVE_ORDER)
      if (spec.environment == null || !spec.purge) desired.putAll(variables)
      if (spec.environment != null) desired.putAll(spec.environment)

      def changed = labels != desiredLabels || variables != desired
      if (apply && changed) {
          if (labels != desiredLabels) worker.setLabelString(desiredLabels.join(' '))
          if (variables != desired) {
              if (desired.isEmpty()) {
                  props.remove(EnvironmentVariablesNodeProperty.class)
              } else {
                  def entries = desired.collect { key, value -> new EnvironmentVariablesNodeProperty.Entry(key, value) }
                  def replacement = new EnvironmentVariablesNodeProperty(entries)
                  if (current == null) props.add(replacement)
                  else props.replace(current, replacement)
              }
          }
          if (!controller.updateNode(worker)) throw new IllegalStateException("Jenkins node changed during update")
      }
      println(changed ? 'changed' : 'unchanged')
    GROOVY
    raise 'Unexpected Jenkins node settings response' unless %w(changed unchanged).include?(result)

    result == 'changed'
  end
end
