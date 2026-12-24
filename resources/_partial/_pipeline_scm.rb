property :repository, String
property :credentials_id, String
property :script_path, String, default: 'Jenkinsfile', regex: %r{\A(?!/|[A-Za-z]:)(?!.*(?:\A|/)\.\.(?:/|\z))[^\\\r\n]+\z}
property :disabled, [true, false], default: true
