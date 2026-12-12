# garuda-border-router

Terraform module + Helm chart + image for the border router (edge egress with egress-setup init container) in the Garuda topology.

The frr-sidecar is injected at admission by the garuda MAP (`garuda-inject-fabric`), not by this chart.

## Layout note

Unlike the other garuda-* component repos, **this repo's Terraform files are at the repo root** (no `kube/` subdir). Consume via:

    source = "git::https://github.com/garuda-tunnel/border-router.git?ref=vX.Y.Z"

with **no** `//subdir` suffix, and the required `oci_prefix` input (see Inputs).

- Helm chart: `oci://ghcr.io/garuda-tunnel/charts/border-router` (published per release as `X.Y.Z`).
- Image: `ghcr.io/garuda-tunnel/garuda-border-router` (published per release as `X.Y.Z` and `vX.Y.Z`).

## Vanilla guest contract

This module accepts `annotations`, `labels`, and `configmaps` inputs from
`garuda_guest`. The chart owns egress setup; the platform owns FRR injection.
`ospf.router_id` still supplies the dummy interface address to egress setup.
Pass matching routing identity in the fabric intent.

## Inputs

| Name | Description | Required |
|------|-------------|----------|
| `oci_prefix` | Registry namespace without scheme or trailing slash, e.g. `ghcr.io/garuda-tunnel`. Selects the chart (`oci://<oci_prefix>/charts`) and, when `image` is empty, the image (`<oci_prefix>/garuda-border-router:<chart_version>`). No default: a forgotten pass-through fails instead of silently using a public registry | yes |
| `namespace` | Kubernetes namespace | yes |
| `name` | Deployment name | no (default: `border-router`) |
| `image` | Full image reference for the `egress-setup` container, e.g. a digest pin. Default empty → `<oci_prefix>/garuda-border-router:<chart_version>`. A non-empty value wins over the image derived from `oci_prefix` | no |
| `frr_image` | **Deprecated.** frr-sidecar is MAP-injected; this variable is inert | no |
| `chart_version` | Pinned OCI chart version, exact semver. Default `"1.2.1"`, bumped in lockstep with `Chart.yaml` by the release. Pin it together with the module `?ref=` when upgrading | no |
| `ospf` | OSPF intent object with `router_id`. Required for egress-setup | yes |
| `mtu_policy` | MTU/MSS policy (site_mtu or effective_mtu+fixed_mss) | yes |
| `annotations` | Pod-template annotations from `garuda_guest.annotations` | no |
| `labels` | Pod-template labels from `garuda_guest.labels` | no |
| `configmaps` | Extra ConfigMaps (Tier 2/3 FRR snippets) from `garuda_guest.configmaps` | no |

## Upgrading to the registry-selected module (breaking)

`oci_prefix` is a new required input and there is no default. The module used to
hardcode the public registry for the chart and (with an empty `image`) let the chart
fall back to the public image. Both now follow the prefix.

- Pass the namespace that serves your chart and images. For the public surface:
  `oci_prefix = "ghcr.io/garuda-tunnel"` — this resolves to the same chart
  (`oci://ghcr.io/garuda-tunnel/charts`) and the same image tag
  (`ghcr.io/garuda-tunnel/garuda-border-router:<chart_version>`) as before.
- A root stack that forgets the input fails on `validate`/`plan` with
  `The argument "oci_prefix" is required` (`tofu init` alone does not report
  it); `TF_VAR_oci_prefix` in the environment does not satisfy a module input.
- With an empty `image` the rendered values now always carry `images.border`.
  The chart's plain Helm default is unchanged and public.
