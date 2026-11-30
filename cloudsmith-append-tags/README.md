Cloudsmith Append Tags
======================

A reusable action for appending tags to artifacts already in Cloudsmith.

The motivation is artifacts are created during a SHA-event, like push and pull
request, and later on this SHA is tagged on release; this workflow allows to
append those qualifying labels, allowing to query "Which artifacts are from v1.0.0"?

Inputs
------

- `name` (optional): Artifact name. Defaults to all artifacts with the version
- `version` (optional, default: `${{ github.sha }}`): Artifact version
- `tags` (optional): Tags to add to artifact. Defaults to GitHub context tags
- `namespace` (required): Cloudsmith namespace
- `repository` (required): Cloudsmith repository name
- `api-key` (optional): Cloudsmith API Key (for API key authentication)
- `service-slug` (optional): Cloudsmith Service Slug (for OIDC authentication)

Authentication
--------------

- OICD: Provide `namespace` and `service-slug`, higher precedence
- API Key: Provide `api-key`

If `CLOUDSMITH_API_KEY` environment variable is set, OIDC and API Key set are
skipped. Single space `' '` `service-slug` is considered empty, to allow
overwriting organization-level secrets.

Usage
-----

### Tag artifacts when a release is published

```yaml
on:
  release:
    types: [published]

jobs:
  tag:
    runs-on: ubuntu-slim
    permissions:
      id-token: write

    steps:
      - uses: analogdevicesinc/shared-actions/cloudsmith-append-tags@main
        with:
          namespace: ${{ vars.CLOUDSMITH_NAMESPACE }}
          repository: ${{ vars.CLOUDSMITH_REPOSITORY }}
          service-slug: ${{ secrets.CLOUDSMITH_SERVICE_SLUG }}
```

Tags
----

By default, the tags from the GitHub context are, for event:
- push tag: `refs/tags/<tag>`, `on/push`
- release events: `refs/tags/<tag>`, `on/release`
- push branch: `refs/heads/<branch>`, `on/push`
- pull requests: `refs/pull/<id>/merge`, `refs/heads/<head_ref>`, `refs/base/<base_ref>`, `on/pull_request`

Only push tag and release events are interesting, since push branch and pull
request already have those tags from the other `cloudsmith-*` shared actions.
Provide you own tags set at the `inputs.tags`.
