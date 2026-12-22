GH Upload Pages Artifact
========================

> [!TIP]
> Use [GH Pages Deploy](../gh-pages-deploy) for traditional gh-pages
> branch push (then deploy from branch).

Extension to `actions/upload-pages-artifact` that:

- Generates `sitemap.xml`, `sitemap.sha`, `rss.xml`, `tags.json` and `.nojekyll`.
- Merges the new docs into the previously published site for tags and prs
  deploy.
- Clean-up stale pull request deploys.
- Archives deployed site in the `gh-pages-archive` branch under git lfs.
- Serializes concurrent deploys with a lock.

Deploy a site as github-pages artifact and to github-pages-archieve branch under git lfs.
The artifact is consumed by actions/deploy-pages@v5.
Is protected against forks.

On push, adds artifact to root ./, if tag is not empty, add to ./<tag> as well,
e.g. `tag: ${{ github.ref_type == 'tag' && github.ref_name || '' }}`.
On pull_request, adds to ./pull/<id>

Important: if the workflow runs in other branches, filter the branches as in the example below.
If not, it will write to root and create tags (if tag is not empty) as well!

Also, to allow deployments from pull requests, open
https://github.com/<USER>/documentation/settings/environments page and select
the github-pages environment. Under Deployment branches and tags, keep the
existing main rule, click Add deployment branch or tag rule, and add
refs/pull/*/merge.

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
    - uses: analogdevicesinc/doctools/gh-upload-pages-artifact@action
      with:
        tag: ${{ inputs.tag }}
        path: .

  deploy-gh-pages:
    runs-on: ubuntu-latest
    needs: [build-doc]
    concurrency:
      group: gh-pages
    permissions:
      pages: write
      id-token: write
    if: ${{ github.ref == 'refs/heads/main' || startsWith(github.ref, 'refs/pull/') }}
    environment:
      name: github-pages
      url: ${{ steps.deployment.outputs.page_url }}

    steps:
    - uses: actions/deploy-pages@v5
      id: deployment
```

The `inputs.path` allow to deploy to a different path (`mkdir -p` behaviour).
Please, be cautious when combining with `inputs.tag`, e.g., `path: dev`,
`tag: v1.0`, will store the doc to `dev/` ("unstable dev")
and `dev/v1.0` ("stable dev"). The path input can be helpful when your
repository has multiple 'packages', or you just want to publish a development
version from a branch, without a pull request.

Set `inputs.archive = false` to store and restore the `gh-pages-archive` branch
under git lfs. On public docs deploy, `sitemap.sha` is used for the lastmod sitemap
compute; for private repositories deployed docs cannot be fetched and this combination
raises a warning.
