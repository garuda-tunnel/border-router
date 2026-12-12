# Validates: the root module wires the helm_release to the chart in the registry
#            selected by oci_prefix, with the router_id input materialised into
#            the chart values and the image derived unless explicitly overridden.
# Code:      main.tf, variables.tf, outputs.tf
# Assertion: chart repository/chart/version follow oci_prefix/chart_version;
#            rendered values carry name/namespace/images/ospf.router_id;
#            invalid inputs are rejected.
# Method:    tofu test with mock helm/kubernetes providers (command = plan).
mock_provider "helm" {}
mock_provider "kubernetes" {}

variables {
  oci_prefix = "ghcr.io/garuda-tunnel"
  namespace  = "garuda"
  name       = "border-router"
  image      = "ghcr.io/garuda-tunnel/garuda-border-router:latest"
  frr_image  = "ghcr.io/garuda-tunnel/garuda-frr-sidecar:latest"
  ospf = {
    router_id = "198.51.100.50"
  }
  mtu_policy = {
    site_mtu = 1330
  }
}

run "chart_resolves_from_oci" {
  command = plan

  assert {
    condition     = helm_release.border_router.repository == "oci://${var.oci_prefix}/charts"
    error_message = "helm_release.repository must be the charts repository of the selected oci_prefix"
  }
  assert {
    condition     = helm_release.border_router.chart == "border-router"
    error_message = "helm_release.chart must be the OCI chart name 'border-router'"
  }
  assert {
    condition     = can(regex("^\\d+\\.\\d+\\.\\d+$", helm_release.border_router.version))
    error_message = "helm_release.version must be an exact semver from var.chart_version"
  }
}

run "values_carry_identity_and_images" {
  command = plan
  assert {
    condition     = strcontains(helm_release.border_router.values[0], "\"name\": \"border-router\"")
    error_message = "rendered values must include name"
  }
  assert {
    condition     = yamldecode(helm_release.border_router.values[0]).images.border == "ghcr.io/garuda-tunnel/garuda-border-router:latest"
    error_message = "rendered values must carry the explicit border-router image"
  }
  # frr_image is deprecated; frr-sidecar is MAP-injected. images.frr is no longer
  # passed to helm values regardless of var.frr_image.
  assert {
    condition     = !strcontains(helm_release.border_router.values[0], "\"frr\":")
    error_message = "images.frr must never appear in rendered values (frr-sidecar is MAP-injected)"
  }
}

run "values_carry_router_id" {
  command = plan
  assert {
    condition     = strcontains(helm_release.border_router.values[0], "\"router_id\": \"198.51.100.50\"")
    error_message = "rendered values must carry ospf.router_id"
  }
}

run "output_deployment_name" {
  command = plan
  assert {
    condition     = output.deployment_name == "border-router"
    error_message = "output.deployment_name must equal var.name"
  }
}

run "reject_invalid_router_id" {
  command = plan
  variables {
    ospf = { router_id = "not-an-ip" }
  }
  expect_failures = [var.ospf]
}

run "empty_image_selects_registry_image" {
  # With image empty the module names the image itself from oci_prefix and
  # chart_version (the same reference the chart defaults to for the public
  # namespace), so a non-public prefix can never fall back to ghcr.
  command = plan

  variables {
    image = ""
  }

  assert {
    condition     = yamldecode(helm_release.border_router.values[0]).images.border == "ghcr.io/garuda-tunnel/garuda-border-router:${var.chart_version}"
    error_message = "with empty image, images.border must be <oci_prefix>/garuda-border-router:<chart_version>"
  }
  assert {
    condition     = !strcontains(helm_release.border_router.values[0], "\"frr\":")
    error_message = "images.frr must never appear in rendered values (frr-sidecar is MAP-injected)"
  }
}

# The selected namespace drives BOTH the chart lookup and the image, so an
# internal deployment cannot pull the chart from one registry and the image
# from another.
run "selected_registry" {
  command = plan

  variables {
    oci_prefix = "registry.example.net/garuda/registry"
    image      = ""
  }

  assert {
    condition     = helm_release.border_router.repository == "oci://registry.example.net/garuda/registry/charts"
    error_message = "Chart lookup must use the selected namespace."
  }
  assert {
    condition     = yamldecode(helm_release.border_router.values[0]).images.border == "registry.example.net/garuda/registry/garuda-border-router:${var.chart_version}"
    error_message = "An empty image must not fall back to the public image."
  }
  assert {
    condition     = !strcontains(helm_release.border_router.values[0], "ghcr.io")
    error_message = "No public registry reference may remain in the rendered values."
  }
}

run "explicit_image_overrides_selected_registry" {
  command = plan

  variables {
    oci_prefix = "registry.example.net/garuda/registry"
    image      = "registry.example.net/other/garuda-border-router@sha256:2222222222222222222222222222222222222222222222222222222222222222"
  }

  assert {
    condition     = yamldecode(helm_release.border_router.values[0]).images.border == "registry.example.net/other/garuda-border-router@sha256:2222222222222222222222222222222222222222222222222222222222222222"
    error_message = "A non-empty image must win over the image derived from oci_prefix."
  }
  assert {
    condition     = helm_release.border_router.repository == "oci://registry.example.net/garuda/registry/charts"
    error_message = "The chart lookup must still follow oci_prefix when the image is overridden."
  }
}

# oci_prefix is a bare registry namespace: a scheme or a trailing slash would
# yield oci://oci://... or a double slash in the chart and image references.
run "oci_prefix_empty_rejected" {
  command = plan

  variables {
    oci_prefix = ""
  }

  expect_failures = [var.oci_prefix]
}

run "oci_prefix_with_scheme_rejected" {
  command = plan

  variables {
    oci_prefix = "oci://ghcr.io/garuda-tunnel"
  }

  expect_failures = [var.oci_prefix]
}

run "oci_prefix_trailing_slash_rejected" {
  command = plan

  variables {
    oci_prefix = "ghcr.io/garuda-tunnel/"
  }

  expect_failures = [var.oci_prefix]
}

run "mtu_policy_site_mtu_derives_values" {
  command = plan

  variables {
    mtu_policy = {
      site_mtu = 1330
    }
  }

  assert {
    condition     = local.effective_mtu == 1330
    error_message = "site_mtu must derive effective_mtu 1330"
  }

  assert {
    condition     = local.fixed_mss == 1290
    error_message = "site_mtu 1330 must derive fixed_mss 1290"
  }

  assert {
    condition     = strcontains(helm_release.border_router.values[0], "\"fixedMss\": 1290")
    error_message = "site_mtu 1330 must render mtuPolicy.fixedMss: 1290 in helm values"
  }

  assert {
    condition     = strcontains(helm_release.border_router.values[0], "\"mssClampEnabled\": true")
    error_message = "default mtu_policy must render mtuPolicy.mssClampEnabled: true in helm values"
  }
}

run "mtu_policy_explicit_override_honors_values" {
  # explicit override: effective_mtu=1380, fixed_mss=1340 must pass through unchanged.
  command = plan

  variables {
    mtu_policy = {
      effective_mtu = 1380
      fixed_mss     = 1340
    }
  }

  assert {
    condition     = local.effective_mtu == 1380
    error_message = "explicit effective_mtu=1380 must be honored"
  }

  assert {
    condition     = local.fixed_mss == 1340
    error_message = "explicit fixed_mss=1340 must be honored"
  }

  assert {
    condition     = strcontains(helm_release.border_router.values[0], "\"fixedMss\": 1340")
    error_message = "explicit fixed_mss=1340 must render mtuPolicy.fixedMss: 1340 in helm values"
  }
}

run "mtu_policy_clamp_disabled" {
  # mss_clamp_enabled=false must render mtuPolicy.mssClampEnabled: false.
  command = plan

  variables {
    mtu_policy = {
      site_mtu          = 1330
      mss_clamp_enabled = false
    }
  }

  assert {
    condition     = strcontains(helm_release.border_router.values[0], "\"mssClampEnabled\": false")
    error_message = "mss_clamp_enabled=false must render mtuPolicy.mssClampEnabled: false"
  }
}

run "mtu_policy_reject_xor_violation" {
  # Passing both site_mtu and effective_mtu violates the XOR constraint.
  command = plan

  variables {
    mtu_policy = {
      site_mtu      = 1330
      effective_mtu = 1280
    }
  }

  expect_failures = [var.mtu_policy]
}

run "nonempty_image_overrides" {
  command = plan
  variables {
    image = "ghcr.io/garuda-tunnel/garuda-border-router@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  }
  assert {
    condition     = strcontains(helm_release.border_router.values[0], "garuda-border-router@sha256:1111111111111111111111111111111111111111111111111111111111111111")
    error_message = "images.border must carry the override digest when image var is non-empty"
  }
  assert {
    condition     = !strcontains(helm_release.border_router.values[0], "\"frr\":")
    error_message = "images.frr must be omitted when frr_image var is empty"
  }
}

run "passthrough_annotations_labels_configmaps" {
  command = plan
  variables {
    annotations = { "net.garuda-tunnel/router-id" = "10.130.30.5" }
    labels      = { "net.garuda-tunnel/profile" = "border" }
    configmaps  = {}
  }
  # yamlencode produces quoted keys; assert on the exact quoted-key value format.
  assert {
    condition     = strcontains(helm_release.border_router.values[0], "\"net.garuda-tunnel/router-id\": \"10.130.30.5\"")
    error_message = "podAnnotations must carry the injected router-id value"
  }
  assert {
    condition     = strcontains(helm_release.border_router.values[0], "\"net.garuda-tunnel/profile\": \"border\"")
    error_message = "podLabels must carry the injected profile label"
  }
}
