#!/usr/bin/env ruby
# frozen_string_literal: true

require 'openapi/manager'

config_path = YAML.load_file(File.expand_path('../openapi/config.yml', __dir__))
::OpenAPI::Manager.create(config_path)
