# cert-manager issues TLS certificates automatically via Let's Encrypt.
# It must be installed before ArgoCD so ArgoCD's Ingress TLS annotation works.

resource "helm_release" "cert_manager" {
  name             = "cert-manager"
  repository       = "https://charts.jetstack.io"
  chart            = "cert-manager"
  version          = "v1.15.1"
  namespace        = "cert-manager"
  create_namespace = true

  wait    = true
  timeout = 300

  # Install the CRDs (Certificate, ClusterIssuer, etc.) as part of the chart
  set {
    name  = "installCRDs"
    value = "true"
  }

  set {
    name  = "resources.requests.cpu"
    value = "10m"
  }

  set {
    name  = "resources.requests.memory"
    value = "32Mi"
  }

  # Must come after nginx so the ACME HTTP-01 challenge endpoint is reachable
  depends_on = [helm_release.nginx_ingress]
}

# ClusterIssuer: issues Let's Encrypt certificates for any namespace
resource "kubernetes_manifest" "letsencrypt_issuer" {
  manifest = {
    apiVersion = "cert-manager.io/v1"
    kind       = "ClusterIssuer"
    metadata = {
      name = "letsencrypt-prod"
    }
    spec = {
      acme = {
        server = "https://acme-v02.api.letsencrypt.org/directory"
        email  = var.acme_email
        privateKeySecretRef = {
          name = "letsencrypt-prod-key"
        }
        solvers = [{
          http01 = {
            ingress = {
              ingressClassName = "nginx"
            }
          }
        }]
      }
    }
  }

  depends_on = [helm_release.cert_manager]
}
