# Build a Node app and deploy it to Webor

Composite GitHub Action. It asks an existing Webor site which Node version, CPU arch, and entry file a route uses, builds a Linux bundle on the runner, and uploads it with [weborpanel/deploy-action](https://github.com/weborpanel/deploy-action).

The VPS only runs `node <entry>`. It does not run `npm ci` or `npm start`.

Use `runs-on: ubuntu-22.04` and the same CPU arch as the VPS (`amd64` or `arm64`). The action fails if the runner arch does not match the panel. Alpine is not supported.

## Inputs

| Input | Required | Description |
| --- | --- | --- |
| `panel-url` | yes | Panel base URL |
| `token` | yes | Site deploy token (`wbr_dt_…`) |
| `site` | yes | Domain already on the panel |
| `target` | yes | Route name (`api`, `web`, …) |
| `path` | no | App directory with `package.json` and `package-lock.json` (default `.`) |
| `build` | no | npm script to run. Empty runs `build` when `scripts.build` exists. `skip` does not build. |
| `insecure` | no | Skip TLS verify (lab) |

The route must already use a Node runtime. Set **Keep these folders** (for example `uploads`) on the route so deploy does not overwrite them. Upload size is **No limit** unless the site Settings page sets one.

If `path` is a package inside an npm workspace, the action installs that package on its own. Otherwise `npm ci` would put `node_modules` in the workspace root and the uploaded bundle would not contain them.

## Example

```yaml
name: deploy-api
on:
  push:
    branches: [main]
jobs:
  deploy:
    runs-on: ubuntu-22.04
    steps:
      - uses: actions/checkout@v4
      - uses: weborpanel/node-action@v1
        with:
          panel-url: ${{ vars.WEBOR_PANEL_URL }}
          token: ${{ secrets.WEBOR_TOKEN }}
          site: example.com
          target: api
          path: api
```

Static files still use `weborpanel/deploy-action` with `path: web/dist`.
