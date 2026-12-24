require_relative '_helper'
require 'base64'
require 'json'

module Jenkins
  module ManagedJobs
    include Jenkins::Helper

    ITEM_TYPES = {
      folder: 'com.cloudbees.hudson.plugins.folder.Folder',
      pipeline: 'org.jenkinsci.plugins.workflow.job.WorkflowJob',
      multibranch: 'org.jenkinsci.plugins.workflow.multibranch.WorkflowMultiBranchProject',
    }.freeze

    def manage_item(kind, remove: false)
      options = { name: new_resource.name, remove: remove }
      unless remove
        if kind == :folder
          options[:description] = new_resource.description
        else
          raise ArgumentError, 'A Git repository is required' if new_resource.repository.to_s.strip.empty?

          options.merge!(repository: new_resource.repository, script_path: new_resource.script_path, disabled: new_resource.disabled, credentials_id: new_resource.credentials_id)
          options.merge!(branch: new_resource.branch, lightweight: new_resource.lightweight) if kind == :pipeline
        end
      end

      client = executor
      request = lambda do |apply|
        output = client.groovy!(item_script(kind, options.merge(apply: apply)))
        allowed = remove ? %w(unchanged delete) : %w(unchanged create update)
        raise 'Unexpected Jenkins item response' unless allowed.include?(output)

        output
      end

      change = request.call(false)
      return if change == 'unchanged'

      converge_by("#{change} Jenkins #{kind} #{new_resource.name}") { request.call(true) }
    end

    def item_script(kind, options)
      encoded = Base64.strict_encode64(JSON.generate(options))
      <<~GROOVY
        def p = new groovy.json.JsonSlurper().parseText(new String('#{encoded}'.decodeBase64(), 'UTF-8'))
        def root = jenkins.model.Jenkins.get()
        def names = p.name.split('/', -1)
        names.each { jenkins.model.Jenkins.checkGoodName(it) }
        def type = #{ITEM_TYPES.fetch(kind)}.class
        def item = root.getItemByFullName(p.name)
        if (item && (item.class != type || item.fullName != p.name)) throw new IllegalArgumentException('Jenkins item type or name mismatch')
        if (p.remove && !item) { println 'unchanged'; return }
        def parent = names.size() == 1 ? root : root.getItemByFullName(names[0..-2].join('/'))
        if (!parent || (parent != root && parent.class.name != 'com.cloudbees.hudson.plugins.folder.Folder')) {
          throw new IllegalArgumentException('Create the parent folder first')
        }
        if (p.remove) {
          if (#{kind == :folder} && !item.items.empty) throw new IllegalStateException('Refusing to delete a populated folder')
          if (p.apply) item.delete()
          println 'delete'
          return
        }
        def creating = item == null
        if (creating && !p.apply) { println 'create'; return }
        if (creating) item = parent.createProject(type, names.last())
        #{item_configuration(kind)}
        if (!creating && !changed) { println 'unchanged'; return }
        if (p.apply) item.save()
        println(creating ? 'create' : 'update')
      GROOVY
    end

    def item_configuration(kind)
      case kind
      when :folder
        <<~GROOVY
          def changed = (item.description ?: '') != p.description
          if (changed && p.apply) item.setDescription(p.description)
        GROOVY
      when :pipeline
        <<~GROOVY
          def current = item.definition
          if (current && (!(current instanceof org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition) ||
              !(current.scm instanceof hudson.plugins.git.GitSCM) ||
              current.scm.userRemoteConfigs.size() != 1 || current.scm.branches.size() != 1)) {
            throw new IllegalStateException('Expected one Git remote and one branch')
          }
          def remote = current?.scm?.userRemoteConfigs?.first()
          def changed = !current || remote.url != p.repository || remote.credentialsId != p.credentials_id ||
            current.scm.branches.first().name != p.branch || current.scriptPath != p.script_path ||
            current.lightweight != p.lightweight || item.disabled != p.disabled
          if (changed && p.apply) {
            def origin = new hudson.plugins.git.UserRemoteConfig(p.repository, remote?.name, remote?.refspec, p.credentials_id)
            def branch = new hudson.plugins.git.BranchSpec(p.branch)
            def scm = new hudson.plugins.git.GitSCM([origin], [branch], false, [], null, current?.scm?.gitTool, current?.scm?.extensions ?: [])
            def definition = new org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition(scm, p.script_path)
            definition.setLightweight(p.lightweight)
            item.setDisabled(p.disabled)
            item.setDefinition(definition)
          }
        GROOVY
      when :multibranch
        <<~GROOVY
          def sources = item.sourcesList
          if (sources.size() > 1 || (sources && !(sources.first().source instanceof jenkins.plugins.git.GitSCMSource))) {
            throw new IllegalStateException('Expected a single Git branch source')
          }
          def old = sources ? sources.first().source : null
          def changed = !old || old.remote != p.repository || old.credentialsId != p.credentials_id ||
            item.projectFactory.scriptPath != p.script_path || item.disabled != p.disabled
          if (changed && p.apply) {
            def source = new jenkins.plugins.git.GitSCMSource(p.repository)
            source.setId(old ? old.id : java.util.UUID.randomUUID().toString())
            source.setCredentialsId(p.credentials_id)
            source.setTraits(old ? old.traits : [new jenkins.plugins.git.traits.BranchDiscoveryTrait()])
            item.setDisabled(p.disabled)
            item.projectFactory.setScriptPath(p.script_path)
            def entry = new jenkins.branch.BranchSource(source)
            if (old) {
              entry.setStrategy(sources.first().strategy)
              entry.setBuildStrategies(sources.first().buildStrategies)
            }
            item.setSourcesList([entry])
          }
        GROOVY
      end
    end
  end
end
