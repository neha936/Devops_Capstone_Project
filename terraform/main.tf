# Creates a local Kubernetes cluster (kind) with ports mapped to the host:
#   app -> localhost:8080, Prometheus -> localhost:9090, Grafana -> localhost:3000
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "0.4.0"
    }
  }
}

provider "kind" {}

resource "kind_cluster" "capstone" {
  name           = var.cluster_name
  wait_for_ready = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"

      extra_port_mappings {
        container_port = 30080
        host_port      = 8080
      }
      extra_port_mappings {
        container_port = 30090
        host_port      = 9090
      }
      extra_port_mappings {
        container_port = 30030
        host_port      = 3000
      }
    }

    node {
      role = "worker"
    }
  }
}
