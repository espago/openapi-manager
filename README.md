# OpenAPI Manager

A CLI tool and Ruby library for managing OpenAPI docs.

Split your API spec into fragments and merge them into several output specs.
For example, you can keep a shared base doc and build a public spec from it,
plus an internal spec that adds extra servers, endpoints or fields.

- Fragments can be YAML, JSON, Ruby or ERB templates.
- Output specs can be written as YAML, JSON or Ruby.
- Each output can be generated for each locale, using [I18n](https://github.com/ruby-i18n/i18n) translations.

## Installation

### As a CLI tool

```sh
gem install openapi-manager
```

### In a Ruby project

Add the gem to your application's Gemfile:

```bash
bundle add openapi-manager --group development
```

You can generate a scaffold for the Open API fragments and config.

```bash
bundle exec openapi-manager install
```

This creates:

```
bin/openapi                          # script that builds your specs
bin/openapi.rb
openapi/config.yml                   # defines the output specs
openapi/fragments/shared.yml         # example base fragment
openapi/fragments/internal.yml       # example fragment with internal-only additions
openapi/out/                         # where the generated specs go
```

## Usage

### 1. Write fragments

A fragment is a file containing part of an OpenAPI document.
It can be a complete base spec or just the parts you want to add or change.
Fragments can be written in several formats (see [Fragment formats](#fragment-formats)),
but YAML is the simplest:

```yaml
# openapi/fragments/shared.yml
openapi: 3.0.4
info:
  title: Sample API
  version: 0.1.9
servers:
  - url: http://api.example.com/v1
paths:
  /users:
    get:
      summary: Returns a list of users.
```

```yaml
# openapi/fragments/internal.yml
servers:
  - url: http://cert-api.example.com
    description: Certification host
```

### 2. Configure the outputs

`openapi/config.yml` lists the output files you want and the fragments each one is built from.
Fragments are merged in the order they are listed.

```yaml
output:
  - path: openapi/out/public-api.yml
    merge:
      - openapi/fragments/shared.yml

  - path: openapi/out/internal-api.yml
    merge:
      - openapi/fragments/shared.yml
      - openapi/fragments/internal.yml
```

Paths are relative to the directory you run the command from, which is normally the project root.

The config file is rendered with ERB before it is parsed, so you can generate parts of it with Ruby:

```yaml
output:
<% %w[public internal].each do |name| %>
  - path: openapi/out/<%= name %>-api.yml
    merge:
      - openapi/fragments/shared.yml
      - openapi/fragments/<%= name %>.yml
<% end %>
```

### 3. Generate the specs

```bash
bundle exec openapi-manager create
```

You can also run the generated script with `bin/openapi`.
Each output file is written from scratch, replacing any previous version.

## Fragment formats

The format of a fragment is chosen by its file extension:

| Extension        | How it is read                                                 |
| ---------------- | -------------------------------------------------------------- |
| `.yml`, `.yaml`  | Parsed as YAML                                                 |
| `.json`          | Parsed as JSON                                                 |
| `.rb`            | Evaluated as Ruby; the value of the last expression is used    |
| `.erb`           | Rendered as an ERB template                                    |

Extensions can be chained, and they are applied from right to left.
This lets you generate YAML or JSON with ERB or Ruby:

| File               | Processing                                        |
| ------------------ | ------------------------------------------------- |
| `users.yml.erb`    | Render ERB, then parse the result as YAML         |
| `users.json.erb`   | Render ERB, then parse the result as JSON         |
| `users.yml.rb`     | Evaluate Ruby that returns a string, parse as YAML |

A fragment of any format can be merged with fragments of other formats.

### Ruby fragments

A `.rb` fragment must evaluate to a Hash (or any other value that can be merged):

```ruby
# openapi/fragments/paths.rb
{
  'paths' => %w[users payments].to_h do |name|
    ["/#{name}", { 'get' => { 'summary' => "List #{name}" } }]
  end,
}
```

### ERB fragments

```yaml
# openapi/fragments/paths.yml.erb
paths:
<% %w[users payments].each do |name| %>
  /<%= name %>:
    get:
      summary: List <%= name %>
<% end %>
```

Ruby and ERB fragments run with full access to your Ruby environment.
To use your application's code in them (in a Rails app, for example),
load it at the top of `bin/openapi.rb`:

```ruby
require_relative '../config/environment'
```

## Output formats

The format of an output file is chosen by the extension of its `path`:

| Extension       | Output                                                     |
| --------------- | ---------------------------------------------------------- |
| `.yml`, `.yaml` | YAML                                                       |
| `.json`         | JSON                          |
| `.rb`           | A Ruby literal that evaluates to the merged document       |

Any other extension raises an error.

```yaml
output:
  - path: openapi/out/public-api.json
    merge:
      - openapi/fragments/shared.yml
```

## Localized outputs

Add a `locale` list to an output to generate one file per locale.
The locale is inserted before the file extension:

```yaml
output:
  - path: openapi/out/public-api.yml # writes public-api.en.yml and public-api.pl.yml
    locale:
      - en
      - pl
    merge:
      - openapi/fragments/shared.yml.erb
```

For each locale, `I18n.locale` is set and all the fragments are read and merged again.
Ruby and ERB fragments can then use translations:

```yaml
# openapi/fragments/shared.yml.erb
info:
  title: <%= I18n.t('api.title') %>
  description: <%= I18n.t('api.description') %>
```

`openapi-manager` doesn't load the `i18n` gem or your translations by itself.
Add `i18n` to your Gemfile and set it up in `bin/openapi.rb`, for example:

```ruby
require 'i18n'

I18n.load_path += Dir[File.expand_path('../config/locales/*.yml', __dir__)]
I18n.available_locales = %i[en pl]
```

In a Rails app, loading `config/environment` is enough.
Every locale in the `locale` list must be in `I18n.available_locales`.

## Merge rules

Each fragment is merged into the result of the fragments before it:

| Base value | Fragment value  | Result                                         |
| ---------- | --------------- | ---------------------------------------------- |
| Hash       | Hash            | Merged key by key, recursively                 |
| Array      | Array           | Concatenated: base items, then fragment items  |
| String     | String          | Joined with a blank line (`"\n\n"`) in between |
| anything   | any other value | Replaced by the fragment value                 |
| missing    | anything        | Fragment value                                 |

With the example above, `internal-api.yml` gets both the server from
`shared.yml` and the certification server from `internal.yml`.

Joining strings lets fragments add text to descriptions:

```yaml
# shared.yml
info:
  description: Public API for managing users.

# internal.yml
info:
  description: Also includes internal endpoints.
```

The merged `description` is two paragraphs:

```yaml
info:
  description: |-
    Public API for managing users.

    Also includes internal endpoints.
```

Every string is joined this way, including values like `title`, `version`, `summary` or `type`.
To change one of them in a later fragment, use `$$override`.

### Overriding instead of merging

To replace a value completely instead of merging into it,
wrap the new value in a hash whose only key is `$$override`:

```yaml
# Replaces the whole `servers` list instead of appending to it
servers:
  $$override:
    - url: http://localhost:3000
      description: Local server

# Replaces the title instead of joining the two strings
info:
  title:
    $$override: Internal API
```

`$$override` only works when it is the only key in that hash.

## Using from Ruby

You can also generate the specs from Ruby code, for example in a Rake task:

```ruby
require 'openapi/manager'

# Load a config file (rendered with ERB, then parsed as YAML)
OpenAPI::Manager.create_load('openapi/config.yml')

# Or pass the config directly, with symbol keys
OpenAPI::Manager.create(
  output: [
    {
      path: 'openapi/out/public-api.json',
      locale: %w[en pl],
      merge: ['openapi/fragments/shared.yml.erb'],
    },
  ],
)
```

`OpenAPI::Manager.parse_file(path)` reads a single fragment, using the same format rules as above.

## Development

After checking out the repo, run `bin/setup` to install dependencies.
Run `bundle exec rake test` for the tests, `bundle exec rake rubocop` for the linter,
or `bundle exec rake` for both. `bin/console` opens an interactive prompt with the gem loaded.

To install this gem on your local machine, run `bundle exec rake install`.
To release a new version, update the version number in `lib/openapi/manager/version.rb`,
add an entry to `CHANGELOG.md`, and run `bundle exec rake release`.
This creates a git tag for the version, pushes the commits and the tag,
and pushes the `.gem` file to [rubygems.org](https://rubygems.org).

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/espago/openapi-manager.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
