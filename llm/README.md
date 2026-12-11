LLM Agent
=========

Runs a [pi](https://pi.dev) agent review on a branch, tag, PR number, or SHA.

Usage:

```
- uses: analogdevicesinc/shared-actions/llm@main
  with:
    ref: ${{ inputs.ref }}
    prompt-file: ${{ env.prompt_file }}
    api-key: ${{ secrets.PORTKEY_API_KEY }}
    skills: |
      if_base_ref="*recipes*" remote=org/repo@skills skill="cooking"
```

Skills
------

Extra skills from shallow, sparse git clones, one per line, as key=value pairs:

```
remote=<org/repo|git url>[@<branch|tag>] skill=<path> [if_<var>=<glob>...]
```

For example:

```
if_base_ref="*adsp*" remote=org/repo@skills skill="adsp"
```

`org/repo` expands to `https://github.com/org/repo`; without `@<ref>`,
the default branch is cloned.
Conditions match environment variables, such as `base_ref` set by checkout.
Without conditions (default `'*'`), the skill is always loaded.

Secrets
-------

The agent runs inside a namespace with api running through a Caddy proxy,
for example, `github.com.localhost` maps to `github.com` with injected token.

You can pass more api secrets with `inputs.secrets`, one per line:

```
<hostname> <env> ['<header_up>', ...]
```

Example:

```
- uses: analogdevicesinc/shared-actions/llm@main
  with:
    prompt-file: ${{ env.prompt_file }}
    api-key: ${{ secrets.PORTKEY_API_KEY }}
    secrets: |
      my.service.com MY_API_KEY:"${{ secrets.MY_API_KEY }}" ['Authorization "Bearer {env.MY_API_KEY}"']
```

Then the agent uses `my.service.com.localhost` without a token.
`inputs.gh-token` and `inputs.api-key` also sets the proxy accordingly.
See [Caddy header_up](https://caddyserver.com/docs/caddyfile/directives/reverse_proxy#headers).
