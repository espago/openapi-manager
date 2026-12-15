# typed: true
# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'
require 'i18n'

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

    context 'input formats' do
      should 'read .yaml fragments' do
        input = write_yaml('a.yaml', { 'openapi' => '3.1.0' })
        output = path('out.yml')

        OpenAPI::Manager.create(output: [{ path: output, merge: [input] }])

        assert_equal({ 'openapi' => '3.1.0' }, read_yaml(output))
      end

      should 'read .json fragments' do
        input = write_file('a.json', '{"openapi": "3.1.0", "info": {"title": "API"}, "tags": [{"name": "users"}]}')
        output = path('out.yml')

        OpenAPI::Manager.create(output: [{ path: output, merge: [input] }])

        assert_equal(
          { 'openapi' => '3.1.0', 'info' => { 'title' => 'API' }, 'tags' => [{ 'name' => 'users' }] },
          read_yaml(output),
        )
      end

      should 'evaluate .rb fragments and use the returned value' do
        input = write_file('a.rb', <<~RUBY)
          {
            'info' => { 'title' => 'API' },
            'paths' => %w[users payments].to_h { |name| ["/\#{name}", { 'get' => { 'summary' => "List \#{name}" } }] },
          }
        RUBY
        output = path('out.yml')

        OpenAPI::Manager.create(output: [{ path: output, merge: [input] }])

        expected = {
          'info'  => { 'title' => 'API' },
          'paths' => {
            '/users'    => { 'get' => { 'summary' => 'List users' } },
            '/payments' => { 'get' => { 'summary' => 'List payments' } },
          },
        }
        assert_equal expected, read_yaml(output)
      end

      should 'render a .yml.erb fragment and parse the result as YAML' do
        input = write_file('a.yml.erb', <<~ERB)
          info:
            title: API <%= 1 + 1 %>
          paths:
          <% %w[users payments].each do |name| %>
            /<%= name %>:
              get:
                summary: List <%= name %>
          <% end %>
        ERB
        output = path('out.yml')

        OpenAPI::Manager.create(output: [{ path: output, merge: [input] }])

        expected = {
          'info'  => { 'title' => 'API 2' },
          'paths' => {
            '/users'    => { 'get' => { 'summary' => 'List users' } },
            '/payments' => { 'get' => { 'summary' => 'List payments' } },
          },
        }
        assert_equal expected, read_yaml(output)
      end

      should 'render a .json.erb fragment and parse the result as JSON' do
        input = write_file('a.json.erb', '{"info": {"title": "API <%= 1 + 1 %>"}}')
        output = path('out.yml')

        OpenAPI::Manager.create(output: [{ path: output, merge: [input] }])

        assert_equal({ 'info' => { 'title' => 'API 2' } }, read_yaml(output))
      end

      should 'merge fragments of different formats' do
        yml = write_yaml('a.yml', { 'openapi' => '3.1.0', 'tags' => [{ 'name' => 'yml' }] })
        json = write_file('b.json', '{"info": {"title": "API"}, "tags": [{"name": "json"}]}')
        rb = write_file('c.rb', "{ 'info' => { 'version' => '1.0' }, 'tags' => [{ 'name' => 'rb' }] }")
        output = path('out.yml')

        OpenAPI::Manager.create(output: [{ path: output, merge: [yml, json, rb] }])

        expected = {
          'openapi' => '3.1.0',
          'tags'    => [{ 'name' => 'yml' }, { 'name' => 'json' }, { 'name' => 'rb' }],
          'info'    => { 'title' => 'API', 'version' => '1.0' },
        }
        assert_equal expected, read_yaml(output)
      end
    end

    context 'output formats' do
      setup do
        @input = write_yaml('a.yml', { 'info' => { 'title' => 'API' }, 'tags' => [{ 'name' => 'users' }] })
        @expected = { 'info' => { 'title' => 'API' }, 'tags' => [{ 'name' => 'users' }] }
      end

      should 'write .yml files' do
        output = path('out.yml')

        OpenAPI::Manager.create(output: [{ path: output, merge: [@input] }])

        assert_equal @expected, read_yaml(output)
      end

      should 'write .yaml files' do
        output = path('out.yaml')

        OpenAPI::Manager.create(output: [{ path: output, merge: [@input] }])

        assert_equal @expected, read_yaml(output)
      end

      should 'write .json files' do
        output = path('out.json')

        OpenAPI::Manager.create(output: [{ path: output, merge: [@input] }])

        assert_equal '{"info":{"title":"API"},"tags":[{"name":"users"}]}', File.read(output)
      end

      should 'write .rb files that evaluate to the merged content' do
        output = path('out.rb')

        OpenAPI::Manager.create(output: [{ path: output, merge: [@input] }])

        assert_equal @expected, eval(File.read(output)) # rubocop:disable Security/Eval
      end

      should 'write each output in its own format' do
        yml = path('out.yml')
        json = path('out.json')
        rb = path('out.rb')

        OpenAPI::Manager.create(
          output: [
            { path: yml, merge: [@input] },
            { path: json, merge: [@input] },
            { path: rb, merge: [@input] },
          ],
        )

        assert_equal @expected, read_yaml(yml)
        assert_equal '{"info":{"title":"API"},"tags":[{"name":"users"}]}', File.read(json)
        assert_equal @expected, eval(File.read(rb)) # rubocop:disable Security/Eval
      end

      should 'raise for an unknown output extension' do
        output = path('out.txt')

        error = assert_raises(RuntimeError) do
          OpenAPI::Manager.create(output: [{ path: output, merge: [@input] }])
        end
        assert_includes error.message, '`.txt`'
        refute File.exist?(output)
      end
    end

    context 'locales' do
      setup do
        I18n.available_locales = %i[en pl]
        I18n.backend.store_translations(:en, api: { title: 'Payments API' })
        I18n.backend.store_translations(:pl, api: { title: 'API płatności' })
        @input = write_file('a.rb', "{ 'info' => { 'title' => I18n.t('api.title') } }")
      end

      teardown do
        I18n.locale = I18n.default_locale
        I18n.backend.reload!
        I18n.available_locales = nil
      end

      should 'write one file per locale with the locale before the extension' do
        output = path('out.yml')

        OpenAPI::Manager.create(output: [{ path: output, locale: %w[en pl], merge: [@input] }])

        assert_equal({ 'info' => { 'title' => 'Payments API' } }, read_yaml(path('out.en.yml')))
        assert_equal({ 'info' => { 'title' => 'API płatności' } }, read_yaml(path('out.pl.yml')))
        refute File.exist?(output)
      end

      should 'write localized files in the output format' do
        output = path('out.json')

        OpenAPI::Manager.create(output: [{ path: output, locale: %w[en pl], merge: [@input] }])

        assert_equal '{"info":{"title":"Payments API"}}', File.read(path('out.en.json'))
        assert_equal '{"info":{"title":"API płatności"}}', File.read(path('out.pl.json'))
      end

      should 'merge all fragments separately for each locale' do
        shared = write_yaml('shared.yml', { 'openapi' => '3.1.0', 'tags' => [{ 'name' => 'shared' }] })
        localized = write_file('b.rb', "{ 'tags' => [{ 'name' => I18n.locale.to_s }] }")

        OpenAPI::Manager.create(
          output: [{
            path:   path('out.yml'),
            locale: %w[en pl],
            merge:  [shared, @input, localized],
          }],
        )

        assert_equal(
          {
            'openapi' => '3.1.0',
            'tags'    => [{ 'name' => 'shared' }, { 'name' => 'en' }],
            'info'    => { 'title' => 'Payments API' },
          },
          read_yaml(path('out.en.yml')),
        )
        assert_equal(
          {
            'openapi' => '3.1.0',
            'tags'    => [{ 'name' => 'shared' }, { 'name' => 'pl' }],
            'info'    => { 'title' => 'API płatności' },
          },
          read_yaml(path('out.pl.yml')),
        )
      end

      should 'render .erb fragments separately for each locale' do
        input = write_file('a.yml.erb', <<~ERB)
          info:
            title: <%= I18n.t('api.title') %>
        ERB

        OpenAPI::Manager.create(output: [{ path: path('out.yml'), locale: %w[en pl], merge: [input] }])

        assert_equal({ 'info' => { 'title' => 'Payments API' } }, read_yaml(path('out.en.yml')))
        assert_equal({ 'info' => { 'title' => 'API płatności' } }, read_yaml(path('out.pl.yml')))
      end

      should 'handle localized and non-localized outputs in one config' do
        OpenAPI::Manager.create(
          output: [
            { path: path('localized.yml'), locale: %w[en pl], merge: [@input] },
            { path: path('plain.yml'), merge: [@input] },
          ],
        )

        assert File.exist?(path('localized.en.yml'))
        assert File.exist?(path('localized.pl.yml'))
        assert File.exist?(path('plain.yml'))
        refute File.exist?(path('plain.en.yml'))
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

  #: (String, String) -> String
  def write_file(name, content)
    file_path = path(name)
    File.write(file_path, content)
    file_path
  end

  #: (String) -> Object
  def read_yaml(file_path)
    YAML.load_file(file_path)
  end
end
