# VKS add-on definition

VMware vSphere Kubernetes Service (VKS) 3.8 and later can install a Helm chart as an add-on. It takes the add-on's values schema and defaults from an AddonConfigDefinition (ACD) that the chart carries in `Chart.yaml`, as the annotation `addons.kubernetes.vmware.com/addon-config-definition` (the ACD in YAML, gzip-compressed, then base64-encoded). Without it, VKS generates an ACD with no defaults, and every cluster gets the chart's own defaults.

`addon-config-definition.yaml` is the readable source of that annotation. This folder is not packaged with the chart: the annotation is the form VKS reads. The Traefik partner team maintains it.

## Defaults

| Value | Default |
|---|---|
| target namespace | `traefik`, created by the install |
| `deployment.replicas` | `2` |
| `podDisruptionBudget` | enabled, `maxUnavailable: 1` |
| `ingressClass` | `traefik`, not the cluster default |
| `providers` | Kubernetes CRD and Ingress on, Gateway off |
| `service.spec.type` | `LoadBalancer` |
| `resources` | requests `cpu: 100m`, `memory: 128Mi`; limit `memory: 512Mi` |

## For maintainers

To change a default:

1. Edit `addon-config-definition.yaml`.
2. Run `make vks-acd`. It rewrites the annotation in `traefik/Chart.yaml` and `traefik/tests/values/vks-addon-defaults.yaml`, which `traefik/tests/vks-addon_test.yaml` renders.
3. Run `make test`.
4. Commit the three files.

The ACD is named `traefik.<chart version>`, so `make changelog` runs the same generator at release. The CI runs `make vks-acd` and fails if it changes a file. The target needs [mise](https://mise.jdx.dev).

Kubernetes applies a nested default only when its parent object exists, so every object in the schema carries `default: {}`: an empty AddonConfig then gets every default above. `hack/vks-acd.sh` refuses to write anything when an object under `helmValues` or `helmOptions` lacks `type: object` or `default: {}`, or when an object under `helmValues` lacks `x-kubernetes-preserve-unknown-fields: true`.

To read the annotation:

```bash
yq '.annotations["addons.kubernetes.vmware.com/addon-config-definition"]' traefik/Chart.yaml | base64 -d | gzip -d -c
```

## For VKS users

### Defaults you can change but not remove

VKS applies a default again when its key is removed from the AddonConfig, so these values are always set:

- `deployment.replicas` (`2`). Set it to `1` before you configure ACME, through `certificatesResolvers` or ACME arguments, or turn on `persistence`: with two replicas, ACME runs two accounts, and the second pod cannot mount a ReadWriteOnce volume. With `autoscaling.enabled: true`, the chart leaves the replica count to the HorizontalPodAutoscaler. Another autoscaler, such as KEDA, sees its count reset at each Helm upgrade.
- `resources.requests` and `resources.limits.memory`.
- `podDisruptionBudget.maxUnavailable` (`1`). To keep a number of pods up instead, set `podDisruptionBudget.minAvailable` and clear this one with `maxUnavailable: ""`: the chart fails when both are set, and VKS treats `null` as a removed key. Keep `minAvailable` below `deployment.replicas`. With one replica, `minAvailable: 1` allows no eviction and blocks node drains during cluster upgrades, so keep the default there.

### Gateway API

The Gateway provider is off by default. Traefik Proxy v3.8 serves Gateway API routes only when the cluster serves ListenerSet, ReferenceGrant, TCPRoute and TLSRoute at `v1`. With older CRDs, every Gateway API route returns 404, while Ingress and IngressRoute keep working. On VKS, the Gateway API CRDs come with the cluster's Kubernetes release, so one default cannot fit every cluster.

Before you turn the provider on, check the four resources:

```bash
for r in listenersets referencegrants tcproutes tlsroutes; do
  served=$(kubectl get crd "$r.gateway.networking.k8s.io" \
    -o jsonpath='{.spec.versions[?(@.name=="v1")].served}' 2>/dev/null)
  if [ "$served" = "true" ]; then echo "$r: ok"; else echo "$r: v1 not served"; fi
done
```

When all four lines say `ok`, set `providers.kubernetesGateway.enabled: true` in the AddonConfig. The chart then creates the `traefik` GatewayClass and the `traefik-gateway` Gateway.

When a line says `v1 not served`, there are two ways forward:

- Move the cluster to a VKS Kubernetes release whose Gateway API passes the check. The VKS release notes list the Gateway API version of each release.
- Label the Cluster `addon.addons.kubernetes.vmware.com/gateway-api: unmanaged`, so that VKS stops managing the Gateway API CRDs, and install them with the command in [Gateway API CRDs](../../README.md#gateway-api-crds).

With no Gateway API CRDs at all, turning the provider on makes the install fail with `no matches for kind "GatewayClass"`.
