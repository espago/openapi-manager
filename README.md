# OpenAPI Manager

A CLI tool and Ruby library for managing OpenAPI docs.

Split your API spec into YAML fragments and merge them into several output specs.
For example, you can keep a shared base doc and build a public spec from it,
plus an internal spec that adds extra servers, endpoints or fields.

## Installation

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

A fragment is any YAML file containing part of an OpenAPI document.
It can be a complete base spec or just the parts you want to add or change.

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

### 3. Generate the specs

```bash
bundle exec openapi-manager create
```

You can also run the generated script with `bin/openapi`.
Each output file is written from scratch, replacing any previous version.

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
