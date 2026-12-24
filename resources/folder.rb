unified_mode true
provides :jenkins_folder

property :description, String, default: ''

action_class do
  include Jenkins::ManagedJobs
end

action :create do
  manage_item(:folder)
end

action :delete do
  manage_item(:folder, remove: true)
end
