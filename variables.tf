variable "namespace" {
  description = "Existing Kubernetes namespace, sourced from module.garuda_k8s.namespace."
  type        = string
}

variable "name" {
  description = "Deployment name."
  type        = string
  default     = "border-router"

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", var.name))
    error_message = "name must be a valid DNS-1123 label."
  }
}

variable "oci_prefix" {
  description = "Registry namespace without scheme or trailing slash that serves the chart (<oci_prefix>/charts) and, unless image is set, the image (<oci_prefix>/garuda-border-router:<chart_version>). Public surface: ghcr.io/garuda-tunnel."
  type        = string
  nullable    = false

  validation {
    condition = (
      var.oci_prefix != "" &&
      !strcontains(var.oci_prefix, "://") &&
      !endswith(var.oci_prefix, "/")
    )
    error_message = "oci_prefix must be a non-empty registry namespace without a scheme or trailing slash, e.g. ghcr.io/garuda-tunnel."
  }
}

variable "image" {
  description = "Full image reference for the egress-setup container (component-local garuda-border-router build). Empty ⇒ <oci_prefix>/garuda-border-router:<chart_version>; a non-empty value wins over the image derived from oci_prefix."
  type        = string
  default     = ""
}

variable "frr_image" {
  description = "DEPRECATED: frr-sidecar is now MAP-injected by garuda-inject-fabric; this variable is inert and will be removed in a future release. Kept to avoid breaking existing callers."
  type        = string
  default     = ""
}

variable "chart_version" {
  description = "Pinned OCI chart version (exact semver). Bumped in lockstep with Chart.yaml by the release."
  type        = string
  default     = "2.0.3" # x-release-version

  validation {
    condition     = can(regex("^\\d+\\.\\d+\\.\\d+$", var.chart_version))
    error_message = "chart_version must be exact semver MAJOR.MINOR.PATCH (no range, no 'latest')."
  }
}

variable "ospf" {
  description = <<EOT
OSPF intent. The single `router_id` IPv4 is materialised as the dummy0 /32 and
advertised, so it is also the ingress nexthop ipt_server targets
(gw=<router_id>). The interface list (backbone + dummy0) and passive-interface
and transit_provider=false invariants are injected by the chart, not exposed
here.
EOT
  type = object({
    router_id = string
  })

  validation {
    condition     = can(regex("^\\d+\\.\\d+\\.\\d+\\.\\d+$", var.ospf.router_id))
    error_message = "ospf.router_id must be an IPv4-formatted string."
  }
}

variable "annotations" {
  description = "Pod-template annotations. From garuda_guest.annotations."
  type        = map(string)
  default     = {}
}

variable "labels" {
  description = "Pod-template labels. From garuda_guest.labels."
  type        = map(string)
  default     = {}
}

variable "configmaps" {
  description = "Extra ConfigMaps to create before pod admission. From garuda_guest.configmaps."
  type        = map(map(string))
  default     = {}
}

variable "mtu_policy" {
  description = "Site MTU/MSS policy. site_mtu derives effective_mtu and fixed_mss; otherwise effective_mtu and fixed_mss must be supplied explicitly."
  nullable    = false

  type = object({
    site_mtu          = optional(number)
    effective_mtu     = optional(number)
    fixed_mss         = optional(number)
    mss_clamp_enabled = optional(bool, true)
  })

  validation {
    condition = (
      (var.mtu_policy.site_mtu != null && var.mtu_policy.effective_mtu == null && var.mtu_policy.fixed_mss == null) ||
      (var.mtu_policy.site_mtu == null && var.mtu_policy.effective_mtu != null && var.mtu_policy.fixed_mss != null)
    )
    error_message = "Set either mtu_policy.site_mtu or both mtu_policy.effective_mtu and mtu_policy.fixed_mss."
  }

  validation {
    condition = (
      var.mtu_policy.site_mtu == null ||
      (var.mtu_policy.site_mtu >= 1280 && var.mtu_policy.site_mtu <= 1420)
    )
    error_message = "mtu_policy.site_mtu must be between 1280 and 1420."
  }

  validation {
    condition = (
      var.mtu_policy.effective_mtu == null ||
      (var.mtu_policy.effective_mtu >= 1280 && var.mtu_policy.effective_mtu <= 1420)
    )
    error_message = "mtu_policy.effective_mtu must be between 1280 and 1420."
  }

  validation {
    condition = (
      var.mtu_policy.fixed_mss == null ||
      (var.mtu_policy.fixed_mss >= 536 && var.mtu_policy.fixed_mss <= 1460)
    )
    error_message = "mtu_policy.fixed_mss must be between 536 and 1460."
  }

  validation {
    condition = (
      var.mtu_policy.fixed_mss == null ||
      var.mtu_policy.effective_mtu == null ||
      var.mtu_policy.fixed_mss <= var.mtu_policy.effective_mtu - 40
    )
    error_message = "mtu_policy.fixed_mss must be less than or equal to mtu_policy.effective_mtu - 40."
  }
}
