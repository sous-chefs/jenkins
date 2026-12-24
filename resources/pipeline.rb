unified_mode true
provides :jenkins_pipeline
use '_partial/_pipeline_scm'

property :branch, String, default: '*/main'
property :lightweight, [true, false], default: true

action_class do
  include Jenkins::ManagedJobs
end

action :create do
  manage_item(:pipeline)
end

action :delete do
  manage_item(:pipeline, remove: true)
end
