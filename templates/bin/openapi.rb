#!/usr/bin/env ruby
# frozen_string_literal: true

require 'openapi/manager'
require 'yaml'

::OpenAPI::Manager.create_load(File.expand_path('../openapi/config.yml', __dir__))
