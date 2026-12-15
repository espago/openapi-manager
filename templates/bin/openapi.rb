#!/usr/bin/env ruby
# frozen_string_literal: true

require 'openapi/manager'

# uncomment in a Rails app to load its code
# require '../config/environment'

::OpenAPI::Manager.create_load(File.expand_path('../openapi/config.yml', __dir__))
