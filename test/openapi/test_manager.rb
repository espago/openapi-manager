# typed: true
# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'
require 'yaml'

class OpenAPI::TestManager < Minitest::Test
  should 'have a version number' do
    refute_nil ::OpenAPI::Manager::VERSION
  end

  context 'create' do
    setup do
      @dir = Dir.mktmpdir
    end

    teardown do
      FileUtils.remove_entry(@dir)
    end

    should 'write a single input file unchanged to the output' do
      input = write_yaml('a.yml', { 'openapi' => '3.1.0', 'info' => { 'title' => 'API' } })
      output = path('out.yml')

      OpenAPI::Manager.create(output: [{ path: output, merge: [input] }])

      assert_equal({ 'openapi' => '3.1.0', 'info' => { 'title' => 'API' } }, read_yaml(output))
    end

    should 'deep merge multiple input files in order' do
      a = write_yaml(
        'a.yml',
        {
          'openapi' => '3.1.0',
          'info'    => { 'title' => 'API', 'version' => '1.0' },
          'tags'    => [{ 'name' => 'users' }],
        },
      )
      b = write_yaml(
        'b.yml',
        {
          'info' => { 'description' => 'Desc' },
          'tags' => [{ 'name' => 'payments' }],
        },
      )
      output = path('out.yml')

      OpenAPI::Manager.create(output: [{ path: output, merge: [a, b] }])

      expected = {
        'openapi' => '3.1.0',
        'info'    => { 'title' => 'API', 'version' => '1.0', 'description' => 'Desc' },
        'tags'    => [{ 'name' => 'users' }, { 'name' => 'payments' }],
      }
      assert_equal expected, read_yaml(output)
    end

    should 'let later files take precedence for non-string scalar values' do
      a = write_yaml('a.yml', { 'schema' => { 'maxItems' => 1, 'nullable' => false } })
      b = write_yaml('b.yml', { 'schema' => { 'maxItems' => 2, 'nullable' => true } })
      c = write_yaml('c.yml', { 'schema' => { 'maxItems' => 3 } })
      output = path('out.yml')

      OpenAPI::Manager.create(output: [{ path: output, merge: [a, b, c] }])

      assert_equal({ 'schema' => { 'maxItems' => 3, 'nullable' => true } }, read_yaml(output))
    end

    should 'join strings with a blank line between them' do
      a = write_yaml('a.yml', { 'info' => { 'description' => 'Public API.' } })
      b = write_yaml('b.yml', { 'info' => { 'description' => 'Internal endpoints.' } })
      c = write_yaml('c.yml', { 'info' => { 'description' => 'Certification hosts.' } })
      output = path('out.yml')

      OpenAPI::Manager.create(output: [{ path: output, merge: [a, b, c] }])

      assert_equal(
        { 'info' => { 'description' => "Public API.\n\nInternal endpoints.\n\nCertification hosts." } },
        read_yaml(output),
      )
    end

    should 'replace a string marked with the override key' do
      a = write_yaml('a.yml', { 'info' => { 'title' => 'Public API' } })
      b = write_yaml('b.yml', { 'info' => { 'title' => { OpenAPI::Manager::OVERRIDE_KEY => 'Internal API' } } })
      output = path('out.yml')

      OpenAPI::Manager.create(output: [{ path: output, merge: [a, b] }])

      assert_equal({ 'info' => { 'title' => 'Internal API' } }, read_yaml(output))
    end

    should 'replace a string with a non-string value' do
      a = write_yaml('a.yml', { 'example' => 'five' })
      b = write_yaml('b.yml', { 'example' => 5 })
      output = path('out.yml')

      OpenAPI::Manager.create(output: [{ path: output, merge: [a, b] }])

      assert_equal({ 'example' => 5 }, read_yaml(output))
    end

    should 'replace values marked with the override key' do
      a = write_yaml('a.yml', { 'tags' => [{ 'name' => 'users' }], 'info' => { 'title' => 'API', 'version' => '1' } })
      b = write_yaml(
        'b.yml',
        {
          'tags' => { OpenAPI::Manager::OVERRIDE_KEY => [{ 'name' => 'payments' }] },
          'info' => { OpenAPI::Manager::OVERRIDE_KEY => { 'title' => 'New' } },
        },
      )
      output = path('out.yml')

      OpenAPI::Manager.create(output: [{ path: output, merge: [a, b] }])

      assert_equal({ 'tags' => [{ 'name' => 'payments' }], 'info' => { 'title' => 'New' } }, read_yaml(output))
    end

    should 'create every configured output independently' do
      shared = write_yaml('shared.yml', { 'openapi' => '3.1.0', 'tags' => [{ 'name' => 'shared' }] })
      public_api = write_yaml('public.yml', { 'info' => { 'title' => 'Public' } })
      internal_api = write_yaml('internal.yml', { 'info' => { 'title' => 'Internal' } })
      public_out = path('public_out.yml')
      internal_out = path('internal_out.yml')

      OpenAPI::Manager.create(
        output: [
          { path: public_out, merge: [shared, public_api] },
          { path: internal_out, merge: [shared, internal_api] },
        ],
      )

      assert_equal(
        { 'openapi' => '3.1.0', 'tags' => [{ 'name' => 'shared' }], 'info' => { 'title' => 'Public' } },
        read_yaml(public_out),
      )
      assert_equal(
        { 'openapi' => '3.1.0', 'tags' => [{ 'name' => 'shared' }], 'info' => { 'title' => 'Internal' } },
        read_yaml(internal_out),
      )
    end

    should 'not modify the input files' do
      a_content = { 'info' => { 'title' => 'API' }, 'tags' => [{ 'name' => 'a' }] }
      b_content = { 'info' => { 'version' => '1' }, 'tags' => [{ 'name' => 'b' }] }
      a = write_yaml('a.yml', a_content)
      b = write_yaml('b.yml', b_content)

      OpenAPI::Manager.create(output: [{ path: path('out.yml'), merge: [a, b] }])

      assert_equal a_content, read_yaml(a)
      assert_equal b_content, read_yaml(b)
    end

    should 'overwrite an existing output file' do
      input = write_yaml('a.yml', { 'openapi' => '3.1.0' })
      output = write_yaml('out.yml', { 'stale' => true })

      OpenAPI::Manager.create(output: [{ path: output, merge: [input] }])

      assert_equal({ 'openapi' => '3.1.0' }, read_yaml(output))
    end

    should 'raise when an input file does not exist' do
      assert_raises(Errno::ENOENT) do
        OpenAPI::Manager.create(output: [{ path: path('out.yml'), merge: [path('missing.yml')] }])
      end
    end
  end

  private

  #: (String) -> String
  def path(name)
    File.join(@dir, name)
  end

  #: (String, Object) -> String
  def write_yaml(name, content)
    file_path = path(name)
    File.write(file_path, YAML.dump(content))
    file_path
  end

  #: (String) -> Object
  def read_yaml(file_path)
    YAML.load_file(file_path)
  end
end
