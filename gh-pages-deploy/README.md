GH Pages deploy
===============

> [!TIP]
> Use [GH Upload Pages Artifact](../gh-upload-pages-artifact) to pack the doc as
> `github-pages` artifact (followed by ``actions/deploy-pages``) and store in
> git lfs.

Extenstion to `git add . ; git push origin HEAD:gh-pages`:

- Generates `sitemap.xml`, `sitemap.sha`, `rss.xml`, `tags.json` and `.nojekyll`.
- Merges the new docs into the previously published site for tags and prs
  deploy.
- Clean-up stale pull request deploys.

Deploy a path to gh-pages.
Is protected against forks.

On push, adds artifact to root ./, if tag is not empty, add to ./<tag> as well,
e.g. `tag: ${{ github.ref_type == 'tag' && github.ref_name || '' }}`.
On pull_request, adds to ./pull/<id>

Important: if the workflow runs in other branches, filter the branches as in the example below.
If not, it will write to root and create tags (if tag is not empty) as well!


Usage:

```

on:
  push:
    branches:
      - main
      - dev
      - dev/*

  pull_request:

jobs:
  deploy-gh-pages:
    runs-on: [self-hosted, v1]
    permissions:
      contents: write
    if: ${{ github.ref == 'refs/heads/main' || startsWith(github.ref, 'refs/pull/') }}

    steps:
    - uses: analogdevicesinc/doctools/gh-pages-deploy@action
      with:
        tag: ${{ inputs.tag }}
        name: html
        path: .

```

The `inputs.path` allow to deploy to a different path (`mkdir -p` behaviour).
Please, be cautious when combining with `inputs.tag`, e.g., `path: dev`,
`tag: v1.0`, will store the doc to `dev/` ("unstable dev")
and `dev/v1.0` ("stable dev"). The path input can be helpful when your
repository has multiple 'packages', or you just want to publish a development
version from a branch, without a pull request.
