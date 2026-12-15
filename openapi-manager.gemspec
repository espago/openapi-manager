# frozen_string_literal: true

require_relative 'lib/openapi/manager/version'

Gem::Specification.new do |spec|
  spec.name = 'openapi-manager'
  spec.version = OpenAPI::Manager::VERSION
  spec.authors = ['Espago', 'Mateusz Drewniak']
  spec.email = ['matmg24@gmail.com']

  spec.summary = 'A CLI program that helps with managing Open API docs'
  spec.description = <<~DOC
    A CLI program that helps with managing Open API docs.

    Makes it possible to merge different partial docs to create multiple
    versions of the API spec.
  DOC
  spec.homepage = 'https://github.com/espago/openapi-manager'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.4.0'
  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['source_code_uri'] = spec.homepage
  spec.metadata['changelog_uri'] = 'https://raw.githubusercontent.com/espago/openapi-manager/refs/heads/main/CHANGELOG.md'
  spec.metadata['rubygems_mfa_required'] = 'true'

  # Specify which files should be added to the gem when it is released.
  # The `git ls-files -z` loads the files in the RubyGem that have been added into git.
  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ Gemfile .gitignore test/ .github/ .rubocop.yml])
    end
  end
  spec.bindir = 'exe'
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ['lib']

  spec.add_dependency 'erb', '>= 6'
  spec.add_dependency 'json', '>= 2'
  spec.add_dependency 'psych', '>= 3'
  spec.add_dependency 'thor', '> 1', '< 2'
end
