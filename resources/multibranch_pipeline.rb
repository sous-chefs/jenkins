unified_mode true
provides :jenkins_multibranch_pipeline
use '_partial/_pipeline_scm'

action_class do
  include Jenkins::ManagedJobs
end

action :create do
  manage_item(:multibranch)
end

action :delete do
  manage_item(:multibranch, remove: true)
end
