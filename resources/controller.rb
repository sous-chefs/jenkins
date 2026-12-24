unified_mode true
provides :jenkins_controller

property :wait_timeout, Integer, default: 300, callbacks: { 'must be positive' => :positive?.to_proc }
property :poll_interval, Integer, default: 2, callbacks: { 'must be positive' => :positive?.to_proc }

action :wait do
  readiness.wait
end

action :safe_restart do
  converge_by('Request a safe Jenkins restart and wait for a new session') do
    client = authenticated_executor
    probe = readiness
    previous = probe.wait
    client.execute!('safe-restart')
    probe.wait(previous_session: previous)
  end
end

action :quiet_down do
  set_quiet_mode(true)
end

action :resume do
  set_quiet_mode(false)
end

action_class do
  include Jenkins::Helper

  def set_quiet_mode(desired)
    client = authenticated_executor
    current = client.groovy!('println jenkins.model.Jenkins.get().isQuietingDown()')
    raise 'Unexpected Jenkins quiet mode response' unless %w(true false).include?(current)
    return if current == desired.to_s

    command = desired ? 'quiet-down' : 'cancel-quiet-down'
    converge_by("Run Jenkins #{command}") { client.execute!(command) }
  end

  def readiness
    Jenkins::ControllerReadiness.new(endpoint, new_resource.wait_timeout, new_resource.poll_interval)
  end
end
